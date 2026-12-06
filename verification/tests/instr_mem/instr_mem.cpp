#include "simulator.hpp"
#include "waves.hpp"
#include "program.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"

// Loads a two-instruction program built inline into build/programs/instr_mem_test/.
class InstrMemTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{{.program = Program::build_program("instr_mem_test",
        "addi t1, zero, 255\n"     // 0x0FF00313 at 0xBFC00000
        "addi a0, zero, 0\n"),     // 0x00000513 at 0xBFC00004
        .trace_path = current_test_trace_path()}};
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
