// Pipeline behaviour on the whole CPU: forwarding, load-use stalls and branch flushes.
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

TEST_F(Pipeline, ForwardingNeedsNoStalls) {
    const auto perf = run("forwarding",
        "addi t0, zero, 1\n"
        "addi t0, zero, 5\n"  // t0 written twice: the newest value must win
        "addi t1, t0, 1\n"    // t0 forwarded from Memory
        "addi t2, t0, 2\n"    // t0 forwarded from Write Back
        "addi t3, t0, 3\n"    // t0 read in Decode in the same cycle it is written back
        "addi zero, zero, 9\n"
        "add  t4, zero, zero\n"); // writes to x0 are never forwarded
    EXPECT_REG("t1", 6);
    EXPECT_REG("t2", 7);
    EXPECT_REG("t3", 8);
    EXPECT_REG("t4", 0);
    EXPECT_EQ(perf.stalls, 0u);
}

TEST_F(Pipeline, OnlyAnImmediateUseOfALoadStalls) {
    const auto perf = run("load_use",
        "addi t0, zero, 42\n"
        "sw   t0, 0x100(zero)\n"
        "lw   t1, 0x100(zero)\n"
        "addi t2, t1, 1\n"     // stalls: needs the load's result straight away
        "lw   t3, 0x100(zero)\n"
        "nop\n"
        "addi t4, t3, 2\n"     // no stall: forwarded from Write Back
        "lw   t5, 0x100(zero)\n"
        "beq  t5, t0, target\n" // stalls, then compares the loaded value and is taken
        "addi a0, zero, 1\n"
        "target:\n");
    EXPECT_REG("t2", 43);
    EXPECT_REG("t4", 44);
    EXPECT_REG("a0", 0);
    EXPECT_EQ(perf.stalls, 2u);
}

TEST_F(Pipeline, OnlyTakenBranchesFlush) {
    const auto perf = run("branches",
        "addi t0, zero, 7\n"
        "sw   t0, 0x100(zero)\n"
        "addi t1, zero, 99\n"
        "bne  zero, zero, skip\n"  // not taken: falls through without a flush
        "addi a0, zero, 1\n"
        "skip:\n"
        "beq  zero, zero, target\n"
        "sw   t1, 0x100(zero)\n"   // wrong path: flushed, must not overwrite the 7
        "addi a1, zero, 1\n"       // wrong path: flushed
        "target:\n"
        "lw   a2, 0x100(zero)\n");
    EXPECT_REG("a0", 1);
    EXPECT_REG("a1", 0);
    EXPECT_REG("a2", 7);
    EXPECT_EQ(perf.branches, 2u);
    EXPECT_EQ(perf.mispredicts, 1u);
}
