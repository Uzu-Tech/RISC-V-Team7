// Self-checking RV32I decoder tests. Control values follow rtl/types.sv.
// Branches only decode to PC_BRANCH here: taken / not taken is tested in branch_unit.
#include "simulator.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"
#include <algorithm>
#include <array>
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
constexpr unsigned PC_PLUS4=0, PC_OFFSET=1, PC_REG=2, PC_BRANCH=3;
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
    void check(unsigned op, unsigned f3, unsigned f7b5, Expected want) {
        std::ostringstream where;
        where << "opcode=0x" << std::hex << op << std::dec << " funct3=" << f3
              << " funct7b5=" << f7b5;
        SCOPED_TRACE(where.str());
        sim->opcode = op;
        sim->funct3 = f3;
        sim->funct7b5 = f7b5;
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
                check(OP_R,f3,f7b5,r);
            }

            // SLLI requires funct7[5]=0. For regular ALU-immediates,
            // instruction bit 30 is part of the signed immediate, not funct7.
            if (!f7b5 || f3 != 1) {
                Expected i;
                i.reg_write = 1;
                i.alu_src = 1;
                i.alu_ctrl = alu_for_funct3(f3,f7b5);
                if (f3 == 0) i.alu_ctrl = ADD; // ADDI (both signs)
                check(OP_IMM,f3,f7b5,i);
            }
        }
} // 10 R-type and 14 I-type combinations, 24 tests total

TEST_F(ControlUnitTest, BranchesSelectBImmediateAndDeferToBranchUnit) {
    // Every branch type (BEQ, BNE, BLT, BGE, BLTU, BGEU) decodes the same way:
    // funct3 goes straight to branch_unit, which compares rs1/rs2 and picks the PC.
    constexpr std::array<unsigned,6> branch_f3{0,1,4,5,6,7};
    for (unsigned f3: branch_f3) {
        Expected e;
        e.imm_src=IMM_B;
        e.pc_src=PC_BRANCH;
        check(OP_BRANCH,f3,0,e);
    }
}

TEST_F(ControlUnitTest, LoadsAndStoresSelectSizeAndSign) {
    // LB, LH, LW, LBU, LHU: funct3[1:0] = size, funct3[2] = unsigned
    for (unsigned f3 : {0u,1u,2u,4u,5u}) {
        Expected load;
        load.reg_write=1; load.alu_src=1; load.result_src=RES_MEM;
        load.mem_size=f3 & 3u;
        load.mem_signed=(f3 & 4u) ? 0 : 1;
        check(OP_LOAD,f3,0,load);
    }
    // SB, SH, SW
    for (unsigned f3 : {0u,1u,2u}) {
        Expected store;
        store.alu_src=1; store.imm_src=IMM_S; store.mem_write=1;
        store.mem_size=f3;
        check(OP_STORE,f3,0,store);
    }
}

TEST_F(ControlUnitTest, UpperImmediateAndJumpWriteback) {
    Expected lui;
    lui.reg_write=1; lui.imm_src=IMM_U; lui.result_src=RES_IMM;
    check(OP_LUI,0,0,lui);
    Expected auipc=lui;
    auipc.result_src=RES_PC_IMM;
    check(OP_AUIPC,0,0,auipc);
    Expected jal;
    jal.reg_write=1; jal.imm_src=IMM_J;
    jal.result_src=RES_PC4; jal.pc_src=PC_OFFSET;
    check(OP_JAL,0,0,jal);
    Expected jalr;
    jalr.reg_write=1; jalr.alu_src=1;
    jalr.result_src=RES_PC4; jalr.pc_src=PC_REG;
    check(OP_JALR,0,0,jalr);
}

TEST_F(ControlUnitTest, UnsupportedEncodingsDoNotWriteArchitecturalState) {
    const Expected defaults;
    // The decoder only checks the opcode, so reserved funct3 values for loads, stores,
    // JALR and branches decode like a valid instruction of that opcode. Only unknown
    // opcodes fall back to the defaults.
    for (unsigned op : {0u,0x0bu,0x73u,0x7fu}) check(op,7,1,defaults);
}

TEST_F(ControlUnitTest, RandomisedBranchControlAndDefaultSafety) {
    // Random funct3/funct7b5 must not change a branch's decode, and every opcode the
    // CPU doesn't implement must leave all control signals at their safe defaults.
    std::mt19937 rng(0x5a17aa55u);
    constexpr std::array<unsigned,6> branch_f3{0,1,4,5,6,7};
    constexpr std::array<unsigned,9> implemented{OP_LOAD,OP_IMM,OP_STORE,OP_R,OP_BRANCH,
                                                 OP_LUI,OP_AUIPC,OP_JALR,OP_JAL};
    for (int n=0; n<4000; ++n) {
        Expected branch;
        branch.imm_src=IMM_B;
        branch.pc_src=PC_BRANCH;
        check(OP_BRANCH,branch_f3[rng()%branch_f3.size()],rng()&1u,branch);

        const unsigned op = rng() & 0x7fu;
        if (std::find(implemented.begin(), implemented.end(), op) == implemented.end())
            check(op,rng()&7u,rng()&1u,Expected{});
    }
}

} // namespace

