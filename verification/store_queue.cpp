#include "cpu.hpp"
#include "queue_models.hpp"
#include <gtest/gtest.h>

template<class Model>
void check_queue(const std::string& name, const std::string& hex) {
    ModelRunner<Model> cpu(name, {.program = hex});
    ASSERT_TRUE(cpu.run_until_halt(100 + 60ULL * (L1_CYCLES + MEMORY_CYCLES)));
    EXPECT_EQ(cpu.view().reg("a0"), 0x11803344u);
    EXPECT_EQ(cpu.view().reg("a1"), 0xffffff80u);
    EXPECT_EQ(cpu.view().reg("a2"), 0x11803344u);
    EXPECT_EQ(cpu.view().reg("a3"), 0x4433aa11u);
    EXPECT_EQ(cpu.view().reg("a4"), 0x4433aa11u);
}

TEST(StoreQueue, LatestByteWinsAcrossLinesAndSurvivesDrain) {
    const std::string name = "queued_byte_order";
    const auto hex = Program::build_program(name, R"(
        li t0, 271
        li t1, 0x11223344
        li t2, 128
        li t3, 0x44332211
        li t4, 170
        sw t1, 0(t0)
        sb t2, 2(t0)
        lw a0, 0(t0)
        lb a1, 2(t0)
        sw t3, 32(t0)
        sw t3, 64(t0)
        sw t3, 96(t0)
        sw t3, 128(t0)
        sw t3, 160(t0)
        lw a2, 0(t0)
        lw t5, 160(t0)
        sb t4, 161(t0)
        lw a3, 160(t0)
        li t6, 2048
        add t0, t0, t6
        lw t5, 160(t0)
        add t0, t0, t6
        lw t5, 160(t0)
        li t0, 271
        lw a4, 160(t0)
    )");
    check_queue<VuncachedQueue>(name, hex);
    check_queue<VuncachedForward>(name, hex);
    check_queue<VcachedQueue>(name, hex);
    check_queue<VcachedForward>(name, hex);
}

template<class Model>
unsigned store_then_load(const std::string& name, const std::string& hex) {
    ModelRunner<Model> cpu(name, {.program = hex});
    EXPECT_TRUE(cpu.step(10));
    EXPECT_TRUE(cpu.step(L1_CYCLES + 5));
    auto start = cpu.sim().cycles();
    EXPECT_TRUE(cpu.step(10ULL * (MEMORY_CYCLES + L1_CYCLES)));
    EXPECT_EQ(cpu.view().reg("a0"), 42u);
    return cpu.sim().cycles() - start;
}

TEST(StoreQueue, FullyForwardedLoadCompletesInOneCycle) {
    const std::string name = "queued_forward_timing";
    const auto hex = Program::build_program(name, "li t0, 42\nsw t0, 256(zero)\nlw a0, 256(zero)\n");
    EXPECT_EQ(store_then_load<VcachedForward>(name, hex), 1u);
    EXPECT_EQ(store_then_load<VuncachedForward>(name, hex), 1u);
    EXPECT_GT(store_then_load<VcachedQueue>(name, hex), MEMORY_CYCLES);
    EXPECT_EQ(store_then_load<VuncachedQueue>(name, hex), 2u * MEMORY_CYCLES);
}
