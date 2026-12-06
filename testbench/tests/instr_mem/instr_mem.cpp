#include "test_bench.hpp"
#include "program.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"

// Expected values come from testbench/asm/program.S, built by CMake into build/programs/program/.
class InstrMemTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{{.program = Program::program_path("program")}};
};

TEST_F(InstrMemTest, ReadsFirstInstructionAtBaseAddress) {
    sim->addr = 0xBFC00000u;
    sim.eval();
    EXPECT_EQ(sim->instr, 0x0FF00313u); // addi t1, zero, 255
}

TEST_F(InstrMemTest, ReadsNextInstructionFourBytesLater) {
    sim->addr = 0xBFC00004u;
    sim.eval();
    EXPECT_EQ(sim->instr, 0x00000513u); // addi a0, zero, 0
}

TEST_F(InstrMemTest, CanReturnToAnEarlierAddress) {
    sim->addr = 0xBFC00004u;
    sim.eval();
    EXPECT_EQ(sim->instr, 0x00000513u);

    sim->addr = 0xBFC00000u;
    sim.eval();
    EXPECT_EQ(sim->instr, 0x0FF00313u);
}
