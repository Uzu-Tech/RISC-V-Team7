#include "cpu.hpp"
#include "Vwriteback.h"
#include "Vwriteback___024root.h"
#include <gtest/gtest.h>

TEST(WriteBack, SplitStoreSurvivesDirtyEvictionOfBothLines) {
    const std::string name = "dirty_split_eviction";
    const auto hex = Program::build_program(name, R"(
        li t0, 256
        li t1, 0x12345678
        sw t1, 15(t0)
        sw t1, 4(t0)
        sw t1, 8(t0)
        li t2, -1
        sb t2, 16(t0)
        lw a0, 15(t0)
        li t3, 2048
        add t0, t0, t3
        lw t4, 15(t0)
        add t0, t0, t3
        lw t4, 15(t0)
        li t0, 256
        lw a1, 15(t0)
        lw a2, 4(t0)
        lw a3, 8(t0)
    )");
    ModelRunner<Vwriteback> cpu(name, {.program = hex});
    ASSERT_TRUE(cpu.run_until_halt(100 + 60ULL * (MEMORY_CYCLES + L1_CYCLES)));
    EXPECT_EQ(cpu.view().reg("a0"), 0x1234ff78u);
    EXPECT_EQ(cpu.view().reg("a1"), 0x1234ff78u);
    EXPECT_EQ(cpu.view().reg("a2"), 0x12345678u);
    EXPECT_EQ(cpu.view().reg("a3"), 0x12345678u);
    EXPECT_EQ(cpu.sim()->rootp->top__DOT__u_memory__DOT__ram_writes, 8u);
}
