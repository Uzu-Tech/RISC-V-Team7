#include <cstdint>
#include <vector>

#include "cpu.hpp"

class CpuIntegration : public CpuTestbench {
protected:
    ::testing::AssertionResult run_to_label(TestBench::Simulator<Vdut>& sim, const std::string& label) {
        const auto target = label_pc(label);
        for (std::size_t cycle = 0; cycle < MAX_CYCLES && cpu().pc() != target; ++cycle) {
            sim.tick();
        }
        if (cpu().pc() == target) return ::testing::AssertionSuccess();
        return ::testing::AssertionFailure() << "Did not reach " << label << " at "
            << hex32(target) << ", pc = " << hex32(cpu().pc());
    }
};

TEST_F(CpuIntegration, StoreLoadAndUseOnConsecutiveCycles) {
    auto& sim = load_cpu("store_load_use");
    constexpr auto base = CpuView::IMEM_BASE;
    ASSERT_EQ(cpu().pc(), base);

    for (std::uint32_t offset = 4; offset <= 16; offset += 4) {
        sim.tick();
        ASSERT_EQ(cpu().pc(), base + offset);
    }
    ASSERT_REG("a0", -1);
    ASSERT_REG("a1", -1);

    sim.tick();  // sw
    ASSERT_EQ(cpu().pc(), base + 20);
    ASSERT_REG("a0", -1);

    sim.tick();  // lw consumes the preceding store.
    ASSERT_EQ(cpu().pc(), base + 24);
    ASSERT_REG("a0", 42);
    ASSERT_REG("a1", -1);

    sim.tick();  // addi consumes the preceding load.
    ASSERT_EQ(cpu().pc(), base + 28);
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
    auto& sim = load_cpu("jump_writeback");
    constexpr auto base = CpuView::IMEM_BASE;
    sim.tick();  // lui
    EXPECT_REG("a0", 0x80001000);
    sim.tick();  // auipc at base + 4
    EXPECT_REG("a1", base + 0x1004);
    sim.tick();  // addi

    sim.tick();  // jal
    ASSERT_EQ(cpu().pc(), label_pc("subroutine"));
    EXPECT_REG("a2", label_pc("direct_return"));

    ASSERT_TRUE(run_to_label(sim, "indirect_jump"));
    sim.tick();  // jalr with an odd computed target
    ASSERT_EQ(cpu().pc(), label_pc("indirect_target"));
    EXPECT_REG("a3", label_pc("indirect_return"));

    run_until_halt();
    EXPECT_REG("a7", 7);
}

TEST_F(CpuIntegration, ResetRestartsTheF1Lights) {
    auto& sim = load_cpu("f1");
    ASSERT_TRUE(run_to_label(sim, "next_light"));
    ASSERT_REG("a0", 0);
    sim.tick();  // Leave next_light and run the delay before the first light.
    ASSERT_TRUE(run_to_label(sim, "next_light"));
    ASSERT_REG("a0", 1);

    sim->rst = 1;
    sim.tick();
    ASSERT_EQ(cpu().pc(), CpuView::IMEM_BASE);
    sim->rst = 0;

    ASSERT_TRUE(run_to_label(sim, "next_light"));
    ASSERT_REG("a0", 0);
    sim.tick();
    ASSERT_TRUE(run_to_label(sim, "next_light"));
    EXPECT_REG("a0", 1);
}

TEST_F(CpuIntegration, F1LightsRunThroughACompleteSequence) {
    auto& sim = load_cpu("f1");
    ASSERT_TRUE(run_to_label(sim, "next_light"));
    ASSERT_REG("a0", 0);
    std::uint32_t previous = 0;
    for (std::uint32_t next : {1, 3, 7, 15, 31, 63, 127, 255, 0}) {
        // Observe every clock so an unexpected intermediate light pattern fails.
        for (std::size_t cycle = 0; cycle < MAX_CYCLES && cpu().reg("a0") == previous; ++cycle) {
            sim.tick();
        }
        ASSERT_REG("a0", next) << "after light pattern " << previous;
        previous = next;
    }
}

TEST_F(CpuIntegration, NestedCCallsRestoreTheStackAndReturnTheArraySum) {
    load_cpu("nested_calls_array");
    run_until_halt();
    EXPECT_REG("a0", 20);
    EXPECT_REG("sp", 0x20000);
}
