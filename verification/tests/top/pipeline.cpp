// Pipeline behaviour on the whole CPU: forwarding, load-use stalls and branch/jump flushes.
// Each test runs a short inline program and checks both the results and the performance
// counters (rtl/perf_counter.sv), so a stall or flush that happens when it shouldn't, or
// doesn't happen when it should, fails even if the results come out right.

#include <string>

#include "cpu_testbench.hpp"

class Pipeline : public CpuTestbench {
protected:
    // Run `program` until the instruction at `done:` is about to retire and return the counters.
    // Two NOPs follow `done`, so nothing after it (such as the halt jump) has reached Execute,
    // where stalls and branches are counted.
    Perf run(const std::string& name, const std::string& program) {
        load_cpu("pipeline_" + name, program + "done:\n nop\n nop\n");
        EXPECT_TRUE(run_to_label("done"));
        return cpu().perf();
    }
};

TEST_F(Pipeline, IndependentInstructionsRetireEveryCycle) {
    load_cpu("pipeline_independent",
             "addi t0, zero, 1\n addi t1, zero, 2\n addi t2, zero, 3\n addi t3, zero, 4\n"
             "addi t4, zero, 5\n addi t5, zero, 6\n addi t6, zero, 7\n addi a0, zero, 8\n");
    ASSERT_TRUE(step());  // the pipeline fills
    for (int i = 1; i < 8; ++i) ASSERT_TRUE(tick()) << "no instruction retired in cycle " << i;
    EXPECT_REG("a0", 8);
}

TEST_F(Pipeline, ForwardsFromMemoryWriteBackAndTheRegisterFile) {
    const auto perf = run("forwarding",
        "addi t0, zero, 5\n"
        "addi t1, t0, 1\n"    // t0 forwarded from Memory
        "addi t2, t0, 2\n"    // t0 forwarded from Write Back
        "addi t3, t0, 3\n"    // t0 read in Decode in the same cycle it is written back
        "add  t4, t1, t2\n"); // t1 from the register file, t2 from Write Back
    EXPECT_REG("t1", 6);
    EXPECT_REG("t2", 7);
    EXPECT_REG("t3", 8);
    EXPECT_REG("t4", 13);
    EXPECT_EQ(perf.stalls, 0u);
}

TEST_F(Pipeline, NewestValueIsForwardedWhenARegisterIsWrittenTwice) {
    run("newest_value",
        "addi t0, zero, 1\n"
        "addi t0, zero, 2\n"
        "addi t1, t0, 0\n");  // Memory (2) must win over Write Back (1)
    EXPECT_REG("t1", 2);
}

TEST_F(Pipeline, WritesToX0AreNeverForwarded) {
    run("x0", "addi zero, zero, 5\n add t0, zero, zero\n");
    EXPECT_REG("t0", 0);
}

TEST_F(Pipeline, LoadFollowedByAUseStallsOneCycle) {
    const auto perf = run("load_use",
        "addi t0, zero, 42\n"
        "sw   t0, 0x100(zero)\n"
        "lw   t1, 0x100(zero)\n"
        "addi t2, t1, 1\n");  // needs the load's result straight away
    EXPECT_REG("t2", 43);
    EXPECT_EQ(perf.stalls, 1u);
}

TEST_F(Pipeline, LoadWithOneInstructionGapDoesNotStall) {
    const auto perf = run("load_gap",
        "addi t0, zero, 42\n"
        "sw   t0, 0x100(zero)\n"
        "lw   t1, 0x100(zero)\n"
        "nop\n"
        "addi t2, t1, 1\n");  // forwarded from Write Back instead
    EXPECT_REG("t2", 43);
    EXPECT_EQ(perf.stalls, 0u);
}

TEST_F(Pipeline, MultiplyStallsForALoadAndForwardsTheProduct) {
    const auto perf = run("multiply_forwarding", R"(
        li t0, -1
        sw t0, 0x100(zero)
        li t1, 2
        lw t2, 0x100(zero)
        .insn r 0x33, 3, 1, a0, t2, t1   # mulhu
        .insn r 0x33, 0, 1, a1, t2, t1   # mul
        add a2, a0, a1
        .insn r 0x33, 1, 1, a3, t2, t0   # mulh
        .insn r 0x33, 2, 1, a4, t2, t0   # mulhsu
    )");
    EXPECT_REG("a0", 1);
    EXPECT_REG("a1", 0xfffffffeu);
    EXPECT_REG("a2", 0xffffffffu);
    EXPECT_REG("a3", 0);
    EXPECT_REG("a4", 0xffffffffu);
    EXPECT_EQ(perf.stalls, 1u);
}

TEST_F(Pipeline, ModmulqForwardsBothInputsAndItsSignedResult) {
    const auto perf = run("modmulq_forwarding", R"(
        li t0, 0x123402f6
        li t1, 2
        .insn r 0x0b, 0, 0, a0, t0, t1
        addi a1, a0, 1
    )");
    EXPECT_REG("a0", 0xFFFFFF7Fu);  // MODMULQ(758, 2) = -129
    EXPECT_REG("a1", 0xFFFFFF80u);
    EXPECT_EQ(perf.stalls, 0u);
}

TEST_F(Pipeline, ModmulqStallsForLoadsToEitherInput) {
    const auto perf = run("modmulq_load_use", R"(
        li t0, -758
        li t1, 2
        sw t1, 0x100(zero)
        lw t2, 0x100(zero)
        .insn r 0x0b, 0, 0, a0, t0, t2
        lw t3, 0x100(zero)
        .insn r 0x0b, 0, 0, a1, t3, t0
    )");
    EXPECT_REG("a0", 129);
    EXPECT_REG("a1", 129);
    EXPECT_EQ(perf.stalls, 2u);
}

TEST_F(Pipeline, ModmulqOnlyWritesForSupportedInstructionsOnTheRightPath) {
    run("modmulq_decode", R"(
        li t0, -758
        li t1, 2
        li a0, 55
        li a1, 56
        .insn r 0x0b, 1, 0, a0, t0, t1
        .insn r 0x0b, 0, 1, a1, t0, t1
        beq zero, zero, target
        .insn r 0x0b, 0, 0, a2, t0, t1
    target:
    )");
    EXPECT_REG("a0", 55);
    EXPECT_REG("a1", 56);
    EXPECT_REG("a2", 0);
}

TEST_F(Pipeline, KeccakWriteStallsForALoadAndReadForwardsItsResult) {
    const auto perf = run("keccak_forwarding", R"(
        li t0, 49
        li t1, 0x87654321
        sw t1, 0x100(zero)
        lw t2, 0x100(zero)
        .insn r 0x2b, 0, 0, zero, t0, t2
        addi t3, t0, 0
        .insn r 0x2b, 1, 0, a0, t3, zero
        addi a1, a0, 1
    )");
    EXPECT_REG("a0", 0x87654321u);
    EXPECT_REG("a1", 0x87654322u);
    EXPECT_EQ(perf.stalls, 1u);
}

TEST_F(Pipeline, WrongPathKeccakInstructionsCannotChangeTheState) {
    run("keccak_flush", R"(
        li t0, 1
        beq zero, zero, target
        .insn r 0x2b, 2, 0, zero, zero, zero
        .insn r 0x2b, 0, 0, zero, t0, t0
    target:
        .insn r 0x2b, 1, 0, a0, zero, zero
        .insn r 0x2b, 1, 0, a1, t0, zero
        .insn r 0x2b, 2, 0, zero, zero, zero
        .insn r 0x2b, 1, 0, a2, zero, zero
    )");
    EXPECT_REG("a0", 0);
    EXPECT_REG("a1", 0);
    EXPECT_REG("a2", 1);
}

TEST_F(Pipeline, KeccakAbsorbsAForwardedLoadAndRetiresOnePermutation) {
    const auto perf = run("keccak_permute", R"(
        li t0, 1
        sw t0, 0x100(zero)
        lw t1, 0x100(zero)
        .insn r 0x2b, 3, 0, zero, zero, t1   # KXOR word 0
        .insn r 0x2b, 1, 0, a0, zero, zero
        .insn r 0x2b, 4, 0, zero, zero, zero # KCLEAR
        .insn r 0x2b, 5, 0, zero, zero, zero # KPERM
        .insn r 0x2b, 1, 0, a1, zero, zero
        addi a2, a1, 1
    )");
    EXPECT_REG("a0", 1);
    EXPECT_REG("a1", 0x40e1dde7u);
    EXPECT_REG("a2", 0x40e1dde8u);
    EXPECT_EQ(perf.stalls, 1u); // load-use stalls
    EXPECT_EQ(perf.instrs_retired, 9u);
}

TEST_F(Pipeline, TakenBranchFlushesTheTwoWrongPathInstructions) {
    const auto perf = run("taken_branch",
        "beq  zero, zero, target\n"
        "addi a0, zero, 1\n"  // fetched before the branch resolves, then flushed
        "addi a1, zero, 1\n"
        "target:\n"
        "addi a2, zero, 1\n");
    EXPECT_REG("a0", 0);
    EXPECT_REG("a1", 0);
    EXPECT_REG("a2", 1);
    EXPECT_EQ(perf.branches, 1u);
    EXPECT_EQ(perf.mispredicts, 1u);
}

TEST_F(Pipeline, NotTakenBranchDoesNotFlush) {
    const auto perf = run("not_taken_branch",
        "bne  zero, zero, target\n"
        "addi a0, zero, 1\n"
        "target:\n"
        "addi a1, zero, 1\n");
    EXPECT_REG("a0", 1);
    EXPECT_REG("a1", 1);
    EXPECT_EQ(perf.branches, 1u);
    EXPECT_EQ(perf.mispredicts, 0u);
}

TEST_F(Pipeline, WrongPathStoreDoesNotWriteMemory) {
    run("wrong_path_store",
        "addi t0, zero, 7\n"
        "sw   t0, 0x100(zero)\n"
        "addi t1, zero, 99\n"
        "beq  zero, zero, target\n"
        "sw   t1, 0x100(zero)\n"  // flushed: must not overwrite the 7
        "target:\n"
        "lw   a0, 0x100(zero)\n");
    EXPECT_REG("a0", 7);
}

TEST_F(Pipeline, BranchOnAJustLoadedValueStallsThenResolves) {
    const auto perf = run("load_branch",
        "addi t0, zero, 3\n"
        "sw   t0, 0x100(zero)\n"
        "lw   t1, 0x100(zero)\n"
        "beq  t1, t0, target\n"  // compares the loaded value: one stall, then taken
        "addi a0, zero, 1\n"
        "target:\n"
        "addi a1, zero, 1\n");
    EXPECT_REG("a0", 0);
    EXPECT_REG("a1", 1);
    EXPECT_EQ(perf.stalls, 1u);
    EXPECT_EQ(perf.mispredicts, 1u);
}

TEST_F(Pipeline, JalFlushesAndLinksTheReturnAddress) {
    run("jal",
        "jal  ra, target\n"
        "link:\n"
        "addi a0, zero, 1\n"  // flushed
        "target:\n"
        "addi a1, zero, 1\n");
    EXPECT_REG("a0", 0);
    EXPECT_REG("a1", 1);
    EXPECT_REG("ra", label_pc("link"));
}

TEST_F(Pipeline, JalrJumpsToATargetForwardedFromThePreviousInstruction) {
    run("jalr",
        "la   t0, target\n"   // auipc + addi
        "jalr ra, 0(t0)\n"    // t0 forwarded from Memory
        "addi a0, zero, 1\n"  // flushed
        "target:\n"
        "addi a1, zero, 1\n");
    EXPECT_REG("a0", 0);
    EXPECT_REG("a1", 1);
}
