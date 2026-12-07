// hazard_unit: load-use stalls and branch/jump flushes.
#include <cstdint>

#include "gtest/gtest.h"
#include "simulator.hpp"
#include "Vdut.h"

namespace {

constexpr unsigned RESULT_ALU = 0b000;
constexpr unsigned RESULT_MEM = 0b001;  // a load

struct Inputs {
    unsigned rs1 = 0, rs2 = 0;  // sources of the instruction in Decode (x0 if unused)
    unsigned rd = 0;            // destination of the instruction in Execute
    unsigned result_src = RESULT_ALU;
    bool mispredict = false;    // a branch or jump in Execute redirects fetch
};

struct Outputs {
    bool stall_if, stall_id, flush_id, flush_ex;
};

// Reference behaviour. A load-use hazard holds Fetch and Decode for a cycle and sends a bubble
// into Execute. A redirect discards the two wrong-path instructions in Decode and Execute,
// and takes priority: there is no point stalling an instruction that is being thrown away.
Outputs expected(const Inputs& in) {
    const bool load_use = in.result_src == RESULT_MEM && in.rd != 0 && (in.rs1 == in.rd || in.rs2 == in.rd);
    const bool stall = load_use && !in.mispredict;
    return {stall, stall, in.mispredict, load_use || in.mispredict};
}

class HazardUnitTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim;

    void check(const Inputs& in) {
        sim->rs1_if_id = in.rs1;
        sim->rs2_if_id = in.rs2;
        sim->rsd_id_ex = in.rd;
        sim->result_src = in.result_src;
        sim->branch_mispredict = in.mispredict;
        sim.eval();

        const auto want = expected(in);
        SCOPED_TRACE(::testing::Message() << "rs1=" << in.rs1 << " rs2=" << in.rs2 << " rd=" << in.rd
                     << " result_src=" << in.result_src << " mispredict=" << in.mispredict);
        EXPECT_EQ(bool(sim->stall_if), want.stall_if);
        EXPECT_EQ(bool(sim->stall_id), want.stall_id);
        EXPECT_EQ(bool(sim->flush_id), want.flush_id);
        EXPECT_EQ(bool(sim->flush_ex), want.flush_ex);
    }
};

TEST_F(HazardUnitTest, LoadFollowedByAUseStallsOneCycle) {
    check({.rs1 = 5, .rs2 = 6, .rd = 5, .result_src = RESULT_MEM});  // lw x5; add x7, x5, x6
    check({.rs1 = 6, .rs2 = 5, .rd = 5, .result_src = RESULT_MEM});  // ...or as rs2
}

TEST_F(HazardUnitTest, NonLoadsAndUnrelatedRegistersDoNotStall) {
    check({.rs1 = 5, .rs2 = 6, .rd = 5, .result_src = RESULT_ALU});  // forwarded instead
    check({.rs1 = 6, .rs2 = 7, .rd = 5, .result_src = RESULT_MEM});
}

TEST_F(HazardUnitTest, LoadIntoX0NeverStalls) {
    // Unused sources reach the hazard unit as x0 (top.sv), so this also covers them.
    check({.rs1 = 0, .rs2 = 0, .rd = 0, .result_src = RESULT_MEM});
}

TEST_F(HazardUnitTest, RedirectFlushesDecodeAndExecute) {
    check({.rs1 = 1, .rs2 = 2, .rd = 3, .mispredict = true});
}

TEST_F(HazardUnitTest, RedirectOverridesALoadUseStall) {
    check({.rs1 = 5, .rs2 = 0, .rd = 5, .result_src = RESULT_MEM, .mispredict = true});
}

TEST_F(HazardUnitTest, EveryRegisterCombination) {
    for (unsigned rs = 0; rs < 32; ++rs)
        for (unsigned rd = 0; rd < 32; ++rd)
            for (unsigned src : {RESULT_ALU, RESULT_MEM})
                for (bool mispredict : {false, true}) {
                    check({.rs1 = rs, .rs2 = 0, .rd = rd, .result_src = src, .mispredict = mispredict});
                    check({.rs1 = 0, .rs2 = rs, .rd = rd, .result_src = src, .mispredict = mispredict});
                }
}

}  // namespace
