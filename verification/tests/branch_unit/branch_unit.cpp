// Self-checking tests for rtl/branch_unit.sv: compares rs1/rs2 for the branch type in funct3
// and turns the control unit's PC_BRANCH into PC_OFFSET (taken) or PC_PLUS4 (not taken).
#include "simulator.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"
#include <array>
#include <cstdint>
#include <random>
#include <sstream>

namespace {
// Must match branch_t and pc_src_t in rtl/types.sv.
constexpr unsigned BEQ=0, BNE=1, BLT=4, BGE=5, BLTU=6, BGEU=7;
constexpr std::array<unsigned,6> BRANCH_F3{BEQ,BNE,BLT,BGE,BLTU,BGEU};
constexpr unsigned PC_PLUS4=0, PC_OFFSET=1, PC_REG=2, PC_BRANCH=3;

// Reference model, written from the RV32I spec rather than the RTL.
bool taken(unsigned f3, std::uint32_t rs1, std::uint32_t rs2) {
    const bool eq = rs1 == rs2;
    const bool lt = static_cast<std::int32_t>(rs1) < static_cast<std::int32_t>(rs2);
    const bool ltu = rs1 < rs2;
    return f3==BEQ ? eq : f3==BNE ? !eq :
           f3==BLT ? lt : f3==BGE ? !lt :
           f3==BLTU ? ltu : f3==BGEU ? !ltu : false;
}

class BranchUnitTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{TestBench::Config{.trace_path = std::string{}}};

    void check(unsigned f3, std::uint32_t rs1, std::uint32_t rs2, unsigned pc_src_in, unsigned want) {
        std::ostringstream where;
        where << "funct3=" << f3 << std::hex << " rs1=0x" << rs1 << " rs2=0x" << rs2
              << std::dec << " pc_src_in=" << pc_src_in;
        SCOPED_TRACE(where.str());
        sim->branch_type = f3;
        sim->rs1 = rs1;
        sim->rs2 = rs2;
        sim->pc_src_in = pc_src_in;
        sim.eval();
        EXPECT_EQ(sim->pc_src_out, want);
    }

    void check_branch(unsigned f3, std::uint32_t rs1, std::uint32_t rs2) {
        check(f3, rs1, rs2, PC_BRANCH, taken(f3, rs1, rs2) ? PC_OFFSET : PC_PLUS4);
    }
};

// Values either side of the signed / unsigned boundaries, where lt and ltu disagree.
constexpr std::array<std::uint32_t,7> EDGES{
    0u, 1u, 0x7FFFFFFFu, 0x80000000u, 0x80000001u, 0xFFFFFFFEu, 0xFFFFFFFFu};

TEST_F(BranchUnitTest, BranchesTakenAndNotTakenIncludingSignedUnsigned) {
    for (unsigned f3 : BRANCH_F3)
        for (std::uint32_t rs1 : EDGES)
            for (std::uint32_t rs2 : EDGES)
                check_branch(f3, rs1, rs2);
}

TEST_F(BranchUnitTest, SignedAndUnsignedComparesDisagreeAcrossTheSignBit) {
    // -1 < 1 signed, but 0xFFFFFFFF > 1 unsigned.
    check(BLT,  0xFFFFFFFFu, 1u, PC_BRANCH, PC_OFFSET);
    check(BGE,  0xFFFFFFFFu, 1u, PC_BRANCH, PC_PLUS4);
    check(BLTU, 0xFFFFFFFFu, 1u, PC_BRANCH, PC_PLUS4);
    check(BGEU, 0xFFFFFFFFu, 1u, PC_BRANCH, PC_OFFSET);
}

TEST_F(BranchUnitTest, NonBranchInstructionsPassPcSrcThrough) {
    // Whatever rs1/rs2 and funct3 are, only PC_BRANCH is resolved.
    for (unsigned pc_src : {PC_PLUS4, PC_OFFSET, PC_REG})
        for (unsigned f3=0; f3<8; ++f3) {
            check(f3, 5u, 5u, pc_src, pc_src);
            check(f3, 1u, 0xFFFFFFFFu, pc_src, pc_src);
        }
}

TEST_F(BranchUnitTest, ReservedBranchTypesAreNeverTaken) {
    for (unsigned f3 : {2u,3u})
        for (std::uint32_t rs1 : EDGES)
            for (std::uint32_t rs2 : EDGES)
                check(f3, rs1, rs2, PC_BRANCH, PC_PLUS4);
}

TEST_F(BranchUnitTest, RandomisedBranchDecisions) {
    std::mt19937 rng(0x5a17aa55u);
    for (int n=0; n<4000; ++n) {
        const unsigned f3 = BRANCH_F3[rng()%BRANCH_F3.size()];
        const std::uint32_t rs1 = rng();
        // Make equal operands common enough to exercise BEQ / BNE both ways.
        const std::uint32_t rs2 = (rng() & 3u) == 0 ? rs1 : static_cast<std::uint32_t>(rng());
        check_branch(f3, rs1, rs2);
    }
}

} // namespace
