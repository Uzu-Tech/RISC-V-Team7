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

TEST_F(Pipeline, CountsColdLoadNeighbourHitAndWriteThroughStores) {
    run("cache_hits",
        "addi t0, zero, 42\n"
        "sw   t0, 0x100(zero)\n"
        "lw   t1, 0x100(zero)\n"
        "sb   t0, 0x104(zero)\n"
        "lbu  t2, 0x104(zero)\n");
    const auto cache = cpu().cache_perf();
    EXPECT_EQ(cache.load_misses, 1u);
    EXPECT_EQ(cache.load_hits, 1u);
    EXPECT_EQ(cache.store_misses, 1u);
    EXPECT_EQ(cache.store_hits, 1u);
    EXPECT_REG("t1", 42);
    EXPECT_REG("t2", 42);
}

TEST_F(Pipeline, CountsBothLinesOfACrossingAccess) {
    run("cache_split",
        "lui  t0, 0x12345\n"
        "sw   t0, 0x10f(zero)\n"
        "lw   t1, 0x10f(zero)\n"
        "lw   t2, 0x10f(zero)\n");
    const auto cache = cpu().cache_perf();
    EXPECT_EQ(cache.load_misses, 2u);
    EXPECT_EQ(cache.load_hits, 2u);
    EXPECT_EQ(cache.store_misses, 2u);
    EXPECT_EQ(cache.store_hits, 0u);
    EXPECT_REG("t1", 0x12345000);
    EXPECT_REG("t2", 0x12345000);
}

TEST_F(Pipeline, KeepsTwoWaysAndEvictsTheLeastRecentlyUsedLine) {
    run("cache_lru",
        "addi t0, zero, 0x100\n"
        "lui  t1, 1\n"
        "addi t2, t1, -0x700\n" // 0x900, same cache set as 0x100.
        "lw   zero, 0(t0)\n"
        "lw   zero, 0(t2)\n"
        "lw   zero, 0(t0)\n"
        "lw   zero, 0x100(t1)\n" // 0x1100 evicts 0x900.
        "lw   zero, 0(t0)\n"
        "lw   zero, 0(t2)\n");
    const auto cache = cpu().cache_perf();
    EXPECT_EQ(cache.load_hits, 2u);
    EXPECT_EQ(cache.load_misses, 4u);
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
