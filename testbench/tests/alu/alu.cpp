// Self-checking RV32I ALU tests. Added for Team 7's existing CMake/GoogleTest harness.
#include "test_bench.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"
#include <array>
#include <bit>
#include <cstdint>
#include <random>
#include <sstream>

namespace {
constexpr unsigned ADD=0, SLL=1, SLT=2, SLTU=3, XOR=4,
                   SRL=5, OR=6, AND=7, SUB=8, SRA=13;
constexpr std::array<unsigned,10> OPS{ADD,SLL,SLT,SLTU,XOR,SRL,OR,AND,SUB,SRA};

uint32_t arithmetic_shift_right(uint32_t a, uint32_t b) {
    const unsigned shift = b & 31u;
    if (shift == 0) return a;
    uint32_t result = a >> shift;
    if (a & 0x80000000u) result |= (0xffffffffu << (32 - shift));
    return result;
}

uint32_t reference_alu(unsigned op, uint32_t a, uint32_t b) {
    switch (op) {
        case ADD:  return a + b;                   // 32-bit modular arithmetic
        case SUB:  return a - b;
        case SLL:  return a << (b & 31u);
        case SRL:  return a >> (b & 31u);
        case SRA:  return arithmetic_shift_right(a, b);
        case SLT:  return std::bit_cast<int32_t>(a) < std::bit_cast<int32_t>(b);
        case SLTU: return a < b;
        case XOR:  return a ^ b;
        case OR:   return a | b;
        case AND:  return a & b;
        default:   return 0;
    }
}

class AluTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{TestBench::Config{.trace_path = std::string{}}};

    void check(unsigned op, uint32_t a, uint32_t b) {
        std::ostringstream where;
        where << "ALU op=" << op << " a=0x" << std::hex << a << " b=0x" << b;
        SCOPED_TRACE(where.str());
        sim->ALU_Ctrl = op;
        sim->ALU_op1 = a;
        sim->ALU_op2 = b;
        sim.eval();
        EXPECT_EQ(sim->ALU_out, reference_alu(op, a, b));
    }
};

TEST_F(AluTest, BoundaryValuesAcrossAllOperations) { //check boundary values like 0, 31,22, largest positive and negative numbers, all 1s, all 0s, alternating etc. for all operations
    constexpr std::array<uint32_t,11> edges{
        0u, 1u, 2u, 31u, 32u, 0x7fffffffu, 0x80000000u,
        0xffffffffu, 0xfffffffeu, 0xaaaaaaaa, 0x55555555
    };
    for (auto op : OPS)
        for (auto a : edges)
            for (auto b : edges)
                check(op, a, b);
}
//10 x 11 x 11 = 1210 tests

TEST_F(AluTest, ShiftAmountAlwaysUsesLowFiveBits) { //shift amounts are masked to 5 bits, so test a few values that differ in the high bits but are the same in the low 5 bits
    constexpr std::array<uint32_t,7> amounts{
        0u, 1u, 31u, 32u, 33u, 0xffffffe0u, 0xffffffffu
    };
    for (auto op : {SLL,SRL,SRA})
        for (auto b : amounts)
            for (auto a : {0x80000000u,0x87654321u,0xffffffffu,1u})
                check(op, a, b);
}
// 3 x 7 x 4 = 84 tests

TEST_F(AluTest, SignedVsUnsignedComparisonsAndOverflow) { //signed companrisons, overflow and wraparound tests
    check(SLT,  0xffffffffu, 5u); // -1 < 5
    check(SLTU, 0xffffffffu, 5u); // UINT32_MAX !< 5
    check(SLT,  0x80000000u, 0x7fffffffu);
    check(SLTU, 0x80000000u, 0x7fffffffu);
    check(ADD,  0xffffffffu, 1u); // wraps to zero
    check(SUB,  0u, 1u);          // wraps to UINT32_MAX
    check(SRA,  0x80000000u, 31u);
    check(SRL,  0x80000000u, 31u);
}
// 8 tests

TEST_F(AluTest, DeterministicRandomReferenceComparison) { //random inputs 2000 times for each operation!
    std::mt19937 rng(0x5a17c0deu);
    for (auto op : OPS)
        for (int n = 0; n < 2000; ++n)
            check(op, rng(), rng());
}
// 10 x 2000 = 20,000 tests
} // namespace

