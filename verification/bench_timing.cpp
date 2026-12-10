#include "cpu.hpp"
#include "Vuncached.h"
#include "Vuncached___024root.h"
#include <gtest/gtest.h>

// Independent consecutive loads make their retirement spacing equal to their Memory latency.
template<class Model>
void check_memory_cycles(unsigned store_cycles, unsigned cold_cycles, unsigned warm_cycles) {
    const std::string name = "bench_load_timing";
    const auto hex = Program::build_program(name,
        "addi a0, zero, 42\n"
        "sw   a0, 256(zero)\n"
        "lw   a1, 256(zero)\n"
        "lw   a2, 256(zero)\n");
    ModelRunner<Model> cpu(name, {.program = hex});
    ASSERT_TRUE(cpu.step(10));  // addi
    auto before = cpu.sim().cycles();
    ASSERT_TRUE(cpu.step(store_cycles));
    EXPECT_EQ(cpu.sim().cycles() - before, store_cycles);
    before = cpu.sim().cycles();
    ASSERT_TRUE(cpu.step(cold_cycles));
    EXPECT_EQ(cpu.sim().cycles() - before, cold_cycles);
    EXPECT_EQ(cpu.view().reg("a1"), 42u);
    before = cpu.sim().cycles();
    ASSERT_TRUE(cpu.step(warm_cycles));
    EXPECT_EQ(cpu.sim().cycles() - before, warm_cycles);
    EXPECT_EQ(cpu.view().reg("a2"), 42u);
}

TEST(BenchmarkTiming, CachedAndDirectMemoryAccesses) {
    const unsigned overlap = L1_CYCLES == 1 && MEMORY_CYCLES == 1 ? 1 : 0;
    check_memory_cycles<Vdut>(L1_CYCLES + MEMORY_CYCLES - overlap,
                             L1_CYCLES + 4 * MEMORY_CYCLES - overlap, L1_CYCLES);
    check_memory_cycles<Vuncached>(MEMORY_CYCLES, MEMORY_CYCLES, MEMORY_CYCLES);
}
