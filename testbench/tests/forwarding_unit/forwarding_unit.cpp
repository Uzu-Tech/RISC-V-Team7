// Standalone EX-stage forwarding-selector tests for Team 7's CMake/GoogleTest harness.
// No pipelined top.sv is required. All checks run on the Verilated RTL.
#include "test_bench.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"

#include <cstdint>
#include <random>
#include <sstream>

namespace {

constexpr unsigned REG = 0b00;
constexpr unsigned WB  = 0b01;
constexpr unsigned MEM = 0b10;

struct Inputs {
    uint8_t rs1 = 0;
    uint8_t rs2 = 0;
    bool use1 = false;
    bool use2 = false;
    uint8_t rd_mem = 0;
    bool we_mem = false;
    bool ready_mem = false;
    uint8_t rd_wb = 0;
    bool we_wb = false;
};

unsigned expected_select(uint8_t rs, bool used, const Inputs& in) {
    if (!used || rs == 0) return REG;

    const bool newer_matches = in.we_mem && in.rd_mem != 0 && in.rd_mem == rs;
    if (newer_matches) {
        // A blocked load must not incorrectly fall back to the older WB value.
        return in.ready_mem ? MEM : REG;
    }

    const bool older_matches = in.we_wb && in.rd_wb != 0 && in.rd_wb == rs;
    return older_matches ? WB : REG;
}

class ForwardingUnitTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{TestBench::Config{.trace_path = std::string{}}};

    void check(const Inputs& in) {
        std::ostringstream trace;
        trace << "rs1=" << unsigned(in.rs1) << " rs2=" << unsigned(in.rs2)
              << " used=" << in.use1 << "," << in.use2
              << " MEM={rd=" << unsigned(in.rd_mem) << ",we=" << in.we_mem
              << ",ready=" << in.ready_mem << "}"
              << " WB={rd=" << unsigned(in.rd_wb) << ",we=" << in.we_wb << "}";
        SCOPED_TRACE(trace.str());

        sim->rs1_ex = in.rs1;
        sim->rs2_ex = in.rs2;
        sim->uses_rs1_ex = in.use1;
        sim->uses_rs2_ex = in.use2;
        sim->rd_mem = in.rd_mem;
        sim->reg_write_mem = in.we_mem;
        sim->mem_result_ready = in.ready_mem;
        sim->rd_wb = in.rd_wb;
        sim->reg_write_wb = in.we_wb;
        sim.eval();

        EXPECT_EQ(unsigned(sim->forward_a), expected_select(in.rs1, in.use1, in));
        EXPECT_EQ(unsigned(sim->forward_b), expected_select(in.rs2, in.use2, in));
    }
};

TEST_F(ForwardingUnitTest, NoDependencyUsesSavedRegisterValues) {
    check({.rs1=1, .rs2=2, .use1=true, .use2=true,
           .rd_mem=3, .we_mem=true, .ready_mem=true, .rd_wb=4, .we_wb=true});
    check({.rs1=1, .rs2=2, .use1=true, .use2=true,
           .rd_mem=1, .we_mem=false, .ready_mem=true, .rd_wb=2, .we_wb=false});
}

TEST_F(ForwardingUnitTest, MostRecentExMemResultIsSelected) {
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_mem=5, .we_mem=true, .ready_mem=true});
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_mem=6, .we_mem=true, .ready_mem=true});
    check({.rs1=5, .rs2=5, .use1=true, .use2=true,
           .rd_mem=5, .we_mem=true, .ready_mem=true});
}

TEST_F(ForwardingUnitTest, MemWbResultIsSelectedForOlderDependency) {
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_wb=5, .we_wb=true});
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_wb=6, .we_wb=true});
}

TEST_F(ForwardingUnitTest, ExMemHasPriorityOverMemWbForSameRegister) {
    // add x5,... ; add x5,... ; sub x6,x5,x5
    check({.rs1=5, .rs2=5, .use1=true, .use2=true,
           .rd_mem=5, .we_mem=true, .ready_mem=true,
           .rd_wb=5, .we_wb=true});
}

TEST_F(ForwardingUnitTest, OperandsCanForwardIndependently) {
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_mem=5, .we_mem=true, .ready_mem=true,
           .rd_wb=6, .we_wb=true});
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_mem=6, .we_mem=true, .ready_mem=true,
           .rd_wb=5, .we_wb=true});
}

TEST_F(ForwardingUnitTest, ZeroRegisterAndUnusedSourcesNeverForward) {
    check({.rs1=0, .rs2=0, .use1=true, .use2=true,
           .rd_mem=0, .we_mem=true, .ready_mem=true,
           .rd_wb=0, .we_wb=true});
    // OP-IMM uses rs1 only; instr[24:20] must not count as rs2.
    check({.rs1=5, .rs2=6, .use1=true, .use2=false,
           .rd_mem=6, .we_mem=true, .ready_mem=true,
           .rd_wb=5, .we_wb=true});
    // LUI / AUIPC / JAL do not source rs1 or rs2 from the register file.
    check({.rs1=5, .rs2=6, .use1=false, .use2=false,
           .rd_mem=5, .we_mem=true, .ready_mem=true,
           .rd_wb=6, .we_wb=true});
}

TEST_F(ForwardingUnitTest, UnreadyLoadCannotForwardOrExposeStaleOlderValue) {
    // An EX/MEM load's ALU output is an ADDRESS, not loaded data.
    check({.rs1=5, .rs2=6, .use1=true, .use2=true,
           .rd_mem=5, .we_mem=true, .ready_mem=false,
           .rd_wb=6, .we_wb=true});
    // The older MEM/WB value of x5 must not override the newer loading x5.
    check({.rs1=5, .rs2=5, .use1=true, .use2=true,
           .rd_mem=5, .we_mem=true, .ready_mem=false,
           .rd_wb=5, .we_wb=true});
}

TEST_F(ForwardingUnitTest, AllRegisterNumbersAndFullPriorityMatrix) {
    // Exercise every rs1/rs2 number, and every EX/MEM destination number.
    for (unsigned rs = 0; rs < 32; ++rs) {
        for (unsigned rd = 0; rd < 32; ++rd) {
            check({.rs1=uint8_t(rs), .rs2=uint8_t(rs), .use1=true, .use2=true,
                   .rd_mem=uint8_t(rd), .we_mem=true, .ready_mem=true,
                   .rd_wb=uint8_t(rs), .we_wb=true});
        }
    }
}

TEST_F(ForwardingUnitTest, HundredThousandRandomisedReferenceChecks) {
    std::mt19937 rng(0xF04D1234u);
    for (int i = 0; i < 100000; ++i) {
        check({.rs1=uint8_t(rng() & 31u),
               .rs2=uint8_t(rng() & 31u),
               .use1=bool(rng() & 1u),
               .use2=bool(rng() & 1u),
               .rd_mem=uint8_t(rng() & 31u),
               .we_mem=bool(rng() & 1u),
               .ready_mem=bool(rng() & 1u),
               .rd_wb=uint8_t(rng() & 31u),
               .we_wb=bool(rng() & 1u)});
    }
}

} // namespace
