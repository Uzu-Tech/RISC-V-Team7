#include <cstdint>

#include "gtest/gtest.h"
#include "simulator.hpp"
#include "Vdut.h"

namespace {

enum DivideOp { Div = 4, Divu, Rem, Remu };

class DivideTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim;

    void SetUp() override {
        sim->start = 0;
        sim->rst = 1;
        sim.tick();
        sim->rst = 0;
    }

    void start(DivideOp op, std::uint32_t a, std::uint32_t b) {
        sim->funct3 = op;
        sim->a = a;
        sim->b = b;
        sim->start = 1;
        sim.tick();
        sim->start = 0;
    }

    void check(DivideOp op, std::uint32_t a, std::uint32_t b, std::uint32_t expected) {
        SCOPED_TRACE(::testing::Message() << "funct3=" << op << " a=" << a << " b=" << b);
        start(op, a, b);
        if (b != 0) {
            for (int bit = 0; bit < 32; ++bit) {
                ASSERT_FALSE(sim->done) << "finished after " << bit << " iterations";
                sim.tick();
            }
        }
        ASSERT_TRUE(sim->done);
        EXPECT_EQ(sim->result, expected);
        sim.tick();
        EXPECT_FALSE(sim->done);
    }
};

TEST_F(DivideTest, SignedQuotientTruncatesTowardZero) {
    for (int a : {-17, 17}) {
        for (int b : {-5, 5}) {
            check(Div, a, b, a / b);
            check(Rem, a, b, a % b);
        }
    }
    check(Div, 0x80000000u, -1, 0x80000000u);
    check(Rem, 0x80000000u, -1, 0);
}

TEST_F(DivideTest, UnsignedDivisionUsesAll32Bits) {
    for (std::uint32_t a : {0u, 1u, 0x80000000u, 0xffffffffu}) {
        for (std::uint32_t b : {1u, 3u, 0x80000000u, 0xffffffffu}) {
            check(Divu, a, b, a / b);
            check(Remu, a, b, a % b);
        }
    }
}

TEST_F(DivideTest, ZeroDivisorReturnsAllOnesOrTheDividend) {
    for (std::uint32_t a : {0u, 0x80000001u}) {
        check(Div, a, 0, 0xffffffffu);
        check(Divu, a, 0, 0xffffffffu);
        check(Rem, a, 0, a);
        check(Remu, a, 0, a);
    }
}

TEST_F(DivideTest, IgnoresASecondRequestWhileBusy) {
    start(Rem, -100, 7);
    start(Divu, 1, 0);
    for (int bit = 1; bit < 32; ++bit) {
        ASSERT_FALSE(sim->done);
        sim.tick();
    }
    ASSERT_TRUE(sim->done);
    EXPECT_EQ(static_cast<std::int32_t>(sim->result), -2);
}

TEST_F(DivideTest, ResetCancelsThePendingResult) {
    start(Div, -100, 7);
    sim.tick();
    sim->rst = 1;
    sim.tick();
    sim->rst = 0;
    for (int bit = 0; bit < 32; ++bit) {
        ASSERT_FALSE(sim->done);
        sim.tick();
    }
    ASSERT_FALSE(sim->done);
    check(Div, 81, 9, 9);
}

} 
