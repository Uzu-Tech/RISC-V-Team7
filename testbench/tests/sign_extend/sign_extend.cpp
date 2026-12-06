// Self-checking immediate extraction tests for I/B/S/U/J, with independent bit-field oracle.
#include "test_bench.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"
#include <array>
#include <cstdint>
#include <random>
#include <sstream>

namespace {
constexpr unsigned I=0, B=1, S=2, U=3, J=4;

uint32_t sign_extend_bits(uint32_t x, unsigned width) {
    // Unsigned arithmetic: avoids implementation-defined signed shifts.
    const uint32_t mask = (1u << width) - 1u;
    const uint32_t sign = 1u << (width - 1u);
    x &= mask;
    return (x ^ sign) - sign;
}

uint32_t reference_immediate(uint32_t instr, unsigned kind) { //reference check for c++ to check against our implementation
    switch (kind) {
        case I: return sign_extend_bits((instr >> 20) & 0xfffu, 12);
        case S: {
            const uint32_t raw = ((instr >> 25) << 5) | ((instr >> 7) & 0x1fu);
            return sign_extend_bits(raw, 12);
        }
        case B: {
            const uint32_t raw = (((instr >> 31) & 1u) << 12)
                               | (((instr >>  7) & 1u) << 11)
                               | (((instr >> 25) & 0x3fu) << 5)
                               | (((instr >>  8) & 0xfu) << 1);
            return sign_extend_bits(raw, 13);
        }
        case U: return instr & 0xfffff000u;
        case J: {
            const uint32_t raw = (((instr >> 31) & 1u) << 20)
                               | (((instr >> 12) & 0xffu) << 12)
                               | (((instr >> 20) & 1u) << 11)
                               | (((instr >> 21) & 0x3ffu) << 1);
            return sign_extend_bits(raw, 21);
        }
        default: return 0;
    }
}

class SignExtendTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{TestBench::Config{.trace_path = std::string{}}};
    void check(unsigned kind, uint32_t instr) {
        std::ostringstream where;
        where << "kind=" << kind << " instr=0x" << std::hex << instr;
        SCOPED_TRACE(where.str());
        sim->curr_instr = instr;
        sim->imm_src = kind;
        sim.eval();
        EXPECT_EQ(sim->sign_extended_imm, reference_immediate(instr,kind));
    }
};

TEST_F(SignExtendTest, BoundaryAndSignBitPatterns) { //All five immediate formats with tricky instruction patterns e.g all bits 0, all bits 1, highest bit set, alt 1s and 0s, etc
    constexpr std::array<uint32_t,13> vectors{
        0u, 0xffffffffu, 0x80000000u, 0x7fffffffu, 0x12345000u,
        0x0000007fu, 0x00000f80u, 0x80000f80u, 0x00000800u,
        0x55555555u, 0xaaaaaaaau, 0x00100073u, 0xfff00000u
    };
    for (unsigned kind=I; kind<=J; ++kind)
        for (auto instr : vectors) check(kind, instr);
}
// 5 x 13 = 65 tests

TEST_F(SignExtendTest, MinimumAndMaximumSignedOffsets) {//Pos/neg limits, sign extension, and alignment- checks extreme values
    // All instruction-encoding bits 1 => -2 for B/J (low alignment bit is zero).
    // Sign bit alone => most negative representable offset.
    for (auto kind : {I,B,S,J}) {
        check(kind, 0x80000000u);
        check(kind, 0xffffffffu);
        check(kind, 0x7fffffffu);
    }
    check(U, 0x80000000u);   // 0x80000000 preserved, not extended as 12 bits
    check(U, 0x12345fffu);   // lower 12 bits cleared
}

TEST_F(SignExtendTest, InvalidSelectorReturnsZero) {//imm_src is 3 bits wide but we've only defined 0 to 4 hence 5,6,7 are invalid
    for (unsigned kind=5; kind<=7; ++kind)
        for (uint32_t instr : {0u, 0xffffffffu, 0xabcdef01u})
            check(kind, instr);
}
// 3 x 3 = 9 tests
TEST_F(SignExtendTest, DeterministicRandomBitFieldComparison) { //random instruction bits 3000 times for each kind of immediate
    std::mt19937 rng(0x1aaacedu);
    for (unsigned kind=I; kind<=J; ++kind)
        for (int n=0; n<3000; ++n)
            check(kind, rng());
}
// 5 x 3000 = 15,000 tests

} // namespace

