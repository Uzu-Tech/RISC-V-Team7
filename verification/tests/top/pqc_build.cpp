#include "cpu_testbench.hpp"

// Programs in verification/pqc/ are linked with pqc.ld and start_pqc.S: code in instruction
// memory, constant tables and variables in data memory, loaded from <name>_data.hex.
class PqcBuild : public CpuTestbench {};

TEST_F(PqcBuild, StartupCodeIsAtTheResetAddress) {
    load_cpu("fib_table");
    EXPECT_EQ(label_pc("_start"), CpuView::IMEM_BASE);
}

// fib_table reads its first terms from .rodata, its length from .data and builds the
// sequence in .bss, so a missing data hex or a misplaced section gives the wrong answer.
TEST_F(PqcBuild, FibonacciReadsTablesFromDataMemory) {
    load_cpu("fib_table");
    run_until_halt();
    EXPECT_REG("a0", 4181);  // fib(19)
    EXPECT_REG("sp", 0x20000);
}

TEST_F(PqcBuild, StartupCodeSetsTheStackBeforeMain) {
    load_cpu("fib_table");
    ASSERT_TRUE(run_to_label("main"));
    EXPECT_REG("sp", 0x20000);
}
