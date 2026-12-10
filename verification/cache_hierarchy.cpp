#include "cpu.hpp"
#include "Vlevel3.h"
#include "Vlevel3___024root.h"
#include <gtest/gtest.h>

TEST(CacheHierarchy, DirtyConflictsReachRamAndReloadCorrectly) {
    const std::string name = "dirty_hierarchy";
    // First displace the dirty line through L1 and L2, then conflict in L3.
    const auto hex = Program::build_program(name, R"(
        li t0, 0x8000
        li t1, 0x10000
        li t2, 0x18000
        li a0, 41
        sw a0, 0(t0)
        li t3, 0xa000
        lw t4, 0(t3)
        li t3, 0xc000
        lw t4, 0(t3)
        li t3, 0xe000
        lw t4, 0(t3)
        addi a0, a0, 1
        sw a0, 0(t1)
        addi a0, a0, 1
        sw a0, 0(t2)
        lw a1, 0(t0)
        lw a2, 0(t1)
        lw a3, 0(t2)
    )");
    ModelRunner<Vlevel3> cpu(name, {.program = hex});
    ASSERT_TRUE(cpu.run_until_halt(10000 + 80ULL * MEMORY_CYCLES));
    EXPECT_EQ(cpu.view().reg("a1"), 41u);
    EXPECT_EQ(cpu.view().reg("a2"), 42u);
    EXPECT_EQ(cpu.view().reg("a3"), 43u);
    EXPECT_GT(cpu.sim()->rootp->top__DOT__u_memory__DOT__ram_writes, 0u);
}

TEST(CacheHierarchy, CleanL2HitCostsOneLineTransfer) {
    const std::string name = "timed_l2_hit";
    const auto hex = Program::build_program(name, R"(
        li t0, 0x1000
        li t1, 0x1800
        li t2, 0x2000
        lw a0, 0(t0)
        lw a1, 0(t1)
before_last:
        lw a2, 0(t2)
        lw a3, 0(t0)
    )");
    ModelRunner<Vlevel3> cpu(name, {.program = hex});
    ASSERT_TRUE(cpu.run_to_label("before_last", 10000 + 32ULL * MEMORY_CYCLES));
    cpu.tick();
    const auto before = cpu.sim().cycles();
    ASSERT_TRUE(cpu.step(L1_CYCLES + 13));
    EXPECT_EQ(cpu.sim().cycles() - before, L1_CYCLES + 13);
    EXPECT_EQ(cpu.sim()->rootp->top__DOT__u_memory__DOT__ram_reads, 12u);
}
