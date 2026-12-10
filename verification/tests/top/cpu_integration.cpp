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

TEST_F(CpuIntegration, RecursiveFibonacciRestoresTheStack) {
    load_cpu("fibonacci");
    run_until_halt();
    EXPECT_REG("a0", 55);
    EXPECT_REG("sp", 0x20000);
}

// R-type instructions use the full funct7. I-type instructions use their immediate.
TEST_F(CpuIntegration, DecoderUsesTheFullFunct7) {
    load_cpu("decode_funct7", R"(
        li   a0, 6
        li   a1, 7
        li   a2, 99
        .insn r 0x33, 4, 2, a2, a0, a1   # unsupported funct7, must leave a2 alone
        .insn r 0x33, 4, 1, t1, a1, a0   # div t1, 7, 6
        .insn r 0x33, 0, 1, t0, a0, a1   # mul t0, a0, a1
        sub  a3, a0, a1
        li   a4, -64
        srai a5, a4, 2
        sra  a6, a4, a0
        addi a7, a0, -1                  # funct7 bits = 1111111 (negative immediate)
    )");
    run_until_halt();
    const std::vector<Register> expected = {
        {"a2", 99}, {"t0", 42}, {"t1", 1}, {"a3", -1}, {"a5", -16}, {"a6", -1}, {"a7", 5},
    };
    EXPECT_REGS(expected);
}
