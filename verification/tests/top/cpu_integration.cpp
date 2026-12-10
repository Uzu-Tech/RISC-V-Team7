#include <cstdint>
#include <vector>

#include "cpu_testbench.hpp"

class CpuIntegration : public CpuTestbench {};

// sw, lw and a dependent addi back to back: the load reads the stored word, and the addi
// needs the loaded value straight away (a load-use hazard in the pipeline).
TEST_F(CpuIntegration, StoreLoadAndUseOnConsecutiveInstructions) {
    load_cpu("store_load_use");
    constexpr auto base = CpuView::IMEM_BASE;
    ASSERT_EQ(cpu().pc(), base);

    for (std::uint32_t offset = 0; offset <= 12; offset += 4) {
        ASSERT_TRUE(step());
        ASSERT_EQ(retired_pc(), base + offset);
    }
    ASSERT_REG("a0", -1);
    ASSERT_REG("a1", -1);

    ASSERT_TRUE(step());  // sw
    ASSERT_EQ(retired_pc(), base + 16);
    ASSERT_REG("a0", -1);

    ASSERT_TRUE(step());  // lw consumes the preceding store.
    ASSERT_EQ(retired_pc(), base + 20);
    ASSERT_REG("a0", 42);
    ASSERT_REG("a1", -1);

    ASSERT_TRUE(step());  // addi consumes the preceding load.
    ASSERT_EQ(retired_pc(), base + 24);
    ASSERT_REG("a1", 43);

    run_until_halt();
    const std::vector<Register> expected = {
        {"a2", -1}, {"a3", 0xff}, {"a4", 0xffff80ff}, {"a5", 0x80ff},
        {"a6", 0x80ffaa01}, {"a7", 0x1234aa01},
        {"s0", 42}, {"s1", 99},  // Independent words at 0x100 and 0x10100.
    };
    EXPECT_REGS(expected);
}

TEST_F(CpuIntegration, BranchesSelectWhichStoresExecute) {
    load_cpu("branch_skips_store");
    run_until_halt();
    EXPECT_REG("a0", 1);  // First signed minimum (-3).
    EXPECT_REG("a1", 5);  // Last signed maximum (4).
    EXPECT_REG("a2", 7);  // First unsigned minimum (1), skipping zero padding.
    EXPECT_REG("a3", 9);  // Last unsigned maximum (255).
}

TEST_F(CpuIntegration, EncodesSampleDeltasAndStoresStatusBytes) {
    load_cpu("delta_encode");
    run_until_halt();
    // Starting from zero, the four deltas are 5, -4, -129, 128.
    EXPECT_REG("a0", 0x807ffc05);
    EXPECT_REG("a1", 0x02070100);
    EXPECT_REG("a2", 129);
}

TEST_F(CpuIntegration, JumpsRedirectThePcAndWriteLinkAddresses) {
    load_cpu("jump_writeback");
    constexpr auto base = CpuView::IMEM_BASE;
    ASSERT_TRUE(step());  // lui
    EXPECT_REG("a0", 0x80001000);
    ASSERT_TRUE(step());  // auipc at base + 4
    EXPECT_REG("a1", base + 0x1004);
    ASSERT_TRUE(step());  // addi

    ASSERT_TRUE(step());  // jal
    EXPECT_REG("a2", label_pc("direct_return"));
    ASSERT_TRUE(step());  // The next instruction to finish is the jump target.
    ASSERT_EQ(retired_pc(), label_pc("subroutine"));

    ASSERT_TRUE(run_to_label("indirect_jump"));
    ASSERT_TRUE(step());  // jalr with an odd computed target
    EXPECT_REG("a3", label_pc("indirect_return"));
    ASSERT_TRUE(step());
    ASSERT_EQ(retired_pc(), label_pc("indirect_target"));

    run_until_halt();
    EXPECT_REG("a7", 7);
}

TEST_F(CpuIntegration, ResetRestartsTheF1Lights) {
    load_cpu("f1");
    ASSERT_TRUE(run_to_label("next_light"));
    ASSERT_REG("a0", 0);
    ASSERT_TRUE(step());  // Leave next_light and run the delay before the first light.
    ASSERT_TRUE(run_to_label("next_light"));
    ASSERT_REG("a0", 1);

    reset_cpu();
    ASSERT_EQ(cpu().pc(), CpuView::IMEM_BASE);

    ASSERT_TRUE(run_to_label("next_light"));
    ASSERT_REG("a0", 0);
    ASSERT_TRUE(step());
    ASSERT_TRUE(run_to_label("next_light"));
    EXPECT_REG("a0", 1);
}

TEST_F(CpuIntegration, F1LightsRunThroughACompleteSequence) {
    load_cpu("f1");
    ASSERT_TRUE(run_to_label("next_light"));
    ASSERT_REG("a0", 0);
    std::uint32_t previous = 0;
    for (std::uint32_t next : {1, 3, 7, 15, 31, 63, 127, 255, 0}) {
        // Observe every clock so an unexpected intermediate light pattern fails.
        for (std::size_t cycle = 0; cycle < MAX_CYCLES && cpu().reg("a0") == previous; ++cycle) {
            tick();
        }
        ASSERT_REG("a0", next) << "after light pattern " << previous;
        previous = next;
    }
}

// Every RV32M instruction, with the divide corner cases: dividing by zero and signed overflow.
TEST_F(CpuIntegration, MultipliesAndDividesFollowRv32m) {
    load_cpu("rv32m");
    ASSERT_TRUE(run_to_label("hazards"));
    const std::vector<Register> expected = {
        {"a0", -49}, {"a1", 0x40000000}, {"a2", 0xffffffff}, {"a3", 0xfffffffe},
        {"a4", -3}, {"a5", -1}, {"a6", -3}, {"a7", 1},
        {"s0", 0x7ffffffc}, {"s1", 1}, {"s2", 1}, {"s3", 1},
        {"s4", -1}, {"s5", 0xffffffff}, {"s6", -7}, {"s7", 7},
        {"s8", 0x80000000}, {"s9", 0}, {"s10", 0}, {"s11", 0x80000000},
    };
    EXPECT_REGS(expected);
}

// A divide holds Execute for many cycles. Its operands and result still forward, and it
// still finishes correctly when a cache miss holds the pipeline at the same time.
TEST_F(CpuIntegration, DividesForwardAndWaitForMemory) {
    load_cpu("rv32m");
    run_until_halt();
    const std::vector<Register> expected = {
        {"a0", 14}, {"a1", 15}, {"a2", 2}, {"a3", 1},
        {"a4", 142}, {"a5", 142}, {"a7", 6},
        {"s0", 0xffffffff}, {"s1", 1},
    };
    EXPECT_REGS(expected);
}

TEST_F(CpuIntegration, RecursiveFibonacciRestoresTheStack) {
    load_cpu("fibonacci");
    run_until_halt();
    EXPECT_REG("a0", 55);
    EXPECT_REG("sp", 0x20000);
}
