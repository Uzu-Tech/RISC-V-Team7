// Self-checking RV32I decoder tests. Control values follow rtl/types.sv on rv32i-jump-extension.
#include "test_bench.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"
#include <array>
#include <cstdint>
#include <random>
#include <sstream>

namespace {
// Encoding constants are deliberately separate from the RTL oracle.
constexpr unsigned OP_LOAD=0x03, OP_IMM=0x13, OP_STORE=0x23, OP_R=0x33,
                   OP_BRANCH=0x63, OP_LUI=0x37, OP_AUIPC=0x17,
                   OP_JALR=0x67, OP_JAL=0x6f;
constexpr unsigned ADD=0, SLL=1, SLT=2, SLTU=3, XOR=4, SRL=5,
                   OR=6, AND=7, SUB=8, SRA=13;
constexpr unsigned IMM_I=0, IMM_B=1, IMM_S=2, IMM_U=3, IMM_J=4;
constexpr unsigned PC_PLUS4=0, PC_OFFSET=1, PC_REG=2;
constexpr unsigned RES_ALU=0, RES_MEM=1, RES_IMM=2, RES_PC_IMM=3, RES_PC4=4;
constexpr unsigned BYTE=0, HALF=1, WORD=2;

struct Expected {
    unsigned reg_write=0;
    unsigned imm_src=IMM_I;
    unsigned alu_src=0;
    unsigned alu_ctrl=ADD;
    unsigned mem_write=0;
    unsigned pc_src=PC_PLUS4;
    unsigned result_src=RES_ALU;
    unsigned mem_size=WORD;
    unsigned mem_signed=0;
};

unsigned alu_for_funct3(unsigned f3, unsigned funct7b5) {
    switch(f3) {
        case 0: return funct7b5 ? SUB : ADD;
        case 1: return SLL;
        case 2: return SLT;
        case 3: return SLTU;
        case 4: return XOR;
        case 5: return funct7b5 ? SRA : SRL;
        case 6: return OR;
        case 7: return AND;
        default: return ADD;
    }
}

class ControlUnitTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{TestBench::Config{.trace_path = std::string{}}};
    void check(unsigned op, unsigned f3, unsigned f7b5,
               unsigned eq, unsigned lt, unsigned ltu, Expected want) {
        std::ostringstream where;
        where << "opcode=0x" << std::hex << op << std::dec << " funct3=" << f3
              << " funct7b5=" << f7b5 << " eq=" << eq
              << " lt=" << lt << " ltu=" << ltu;
        SCOPED_TRACE(where.str());
        sim->opcode = op;
        sim->funct3 = f3;
        sim->funct7b5 = f7b5;
        sim->eq = eq;
        sim->lt = lt;
        sim->ltu = ltu;
        sim.eval();
        EXPECT_EQ(sim->reg_write, want.reg_write) << "reg_write";
        EXPECT_EQ(sim->imm_src, want.imm_src) << "imm_src";
        EXPECT_EQ(sim->alu_src, want.alu_src) << "alu_src";
        EXPECT_EQ(sim->alu_ctrl, want.alu_ctrl) << "alu_ctrl";
        EXPECT_EQ(sim->mem_write, want.mem_write) << "mem_write";
        EXPECT_EQ(sim->pc_src, want.pc_src) << "pc_src";
        EXPECT_EQ(sim->result_src, want.result_src) << "result_src";
        EXPECT_EQ(sim->mem_size, want.mem_size) << "mem_size";
        EXPECT_EQ(sim->mem_signed, want.mem_signed) << "mem_signed";
    }
};

TEST_F(ControlUnitTest, RTypeAndImmediateOperations) { //tries combinations of funct3 and funct7b5 for R-type and I-type ALU operations
    for (unsigned f3=0; f3<8; ++f3)
        for (unsigned f7b5=0; f7b5<2; ++f7b5) {
            // In R-type RV32I, funct7[5]=1 is legal only for SUB and SRA.
            // The decoder receives only this bit, so cannot reject every
            // reserved full-funct7 encoding. Test the legal combinations here.
            if (!f7b5 || f3 == 0 || f3 == 5) {
                Expected r;
                r.reg_write = 1;
                r.alu_ctrl = alu_for_funct3(f3,f7b5);
                check(OP_R,f3,f7b5,0,0,0,r);
            }

            // SLLI requires funct7[5]=0. For regular ALU-immediates,
            // instruction bit 30 is part of the signed immediate, not funct7.
            if (!f7b5 || f3 != 1) {
                Expected i;
                i.reg_write = 1;
                i.alu_src = 1;
                i.alu_ctrl = alu_for_funct3(f3,f7b5);
                if (f3 == 0) i.alu_ctrl = ADD; // ADDI (both signs)
                check(OP_IMM,f3,f7b5,0,0,0,i);
            }
        }
} // 10 R-type and 14 I-type combinations, 24 tests total

TEST_F(ControlUnitTest, BranchesTakenAndNotTakenIncludingSignedUnsigned) { //
    // f3 encoding and expected comparison source are from RV32I ISA.
    constexpr std::array<unsigned,6> branch_f3{0,1,4,5,6,7};
    for (unsigned f3: branch_f3)
        for (unsigned eq=0; eq<2; ++eq)
            for (unsigned lt=0; lt<2; ++lt)
                for (unsigned ltu=0; ltu<2; ++ltu) {
                    const bool taken = f3==0 ? eq : f3==1 ? !eq :
                                       f3==4 ? lt : f3==5 ? !lt :
                                       f3==6 ? ltu : !ltu;
                    Expected e;
                    e.imm_src=IMM_B;
                    e.alu_ctrl=(f3==0 || f3==1) ? SUB :
                               (f3==4 || f3==5) ? SLT : SLTU;
                    e.pc_src=taken ? PC_OFFSET : PC_PLUS4;
                    check(OP_BRANCH,f3,0,eq,lt,ltu,e);
                }
}


}

TEST_F(ControlUnitTest, UpperImmediateAndJumpWriteback) {
    Expected lui;
    lui.reg_write=1; lui.imm_src=IMM_U; lui.result_src=RES_IMM;
    check(OP_LUI,0,0,0,0,0,lui);
    Expected auipc=lui;
    auipc.result_src=RES_PC_IMM;
    check(OP_AUIPC,0,0,0,0,0,auipc);
    Expected jal;
    jal.reg_write=1; jal.imm_src=IMM_J;
    jal.result_src=RES_PC4; jal.pc_src=PC_OFFSET;
    check(OP_JAL,0,0,0,0,0,jal);
    Expected jalr;
    jalr.reg_write=1; jalr.alu_src=1;
    jalr.result_src=RES_PC4; jalr.pc_src=PC_REG;
    check(OP_JALR,0,0,0,0,0,jalr);
}

TEST_F(ControlUnitTest, UnsupportedEncodingsDoNotWriteArchitecturalState) {
    const Expected defaults;
    for (unsigned f3 : {3u,6u,7u}) check(OP_LOAD,f3,0,0,0,0,defaults);
    for (unsigned f3 : {3u,4u,5u,6u,7u}) check(OP_STORE,f3,0,0,0,0,defaults);
    for (unsigned f3=1; f3<8; ++f3) check(OP_JALR,f3,0,0,0,0,defaults);
    for (unsigned op : {0u,0x0bu,0x73u,0x7fu}) check(op,7,1,1,1,1,defaults);
    for (unsigned f3 : {2u,3u}) check(OP_BRANCH,f3,0,0,0,0,defaults);
}

TEST_F(ControlUnitTest, RandomisedBranchControlAndDefaultSafety) {
    std::mt19937 rng(0x5a17aa55u);
    constexpr std::array<unsigned,6> branch_f3{0,1,4,5,6,7};
    for (int n=0; n<4000; ++n) {
        const unsigned f3 = branch_f3[rng()%branch_f3.size()];
        const unsigned eq=rng()&1u, lt=rng()&1u, ltu=rng()&1u;
        const bool taken=f3==0?eq:f3==1?!eq:f3==4?lt:f3==5?!lt:f3==6?ltu:!ltu;
        Expected e;
        e.imm_src=IMM_B;
        e.alu_ctrl=f3<2?SUB:f3<6?SLT:SLTU;
        e.pc_src=taken?PC_OFFSET:PC_PLUS4;
        check(OP_BRANCH,f3,rng()&1u,eq,lt,ltu,e);
    }
}

} // namespace

