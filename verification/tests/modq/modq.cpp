#include <array>
#include <cstdint>
#include <random>

#include "gtest/gtest.h"
#include "simulator.hpp"
#include "Vdut.h"

extern "C" {
#include "reduce.h"
}

namespace {

class ModqTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim;

    std::int16_t multiply(std::int16_t a, std::int16_t b) {
        sim->a = static_cast<std::uint16_t>(a);
        sim->b = static_cast<std::uint16_t>(b);
        sim.eval();
        return static_cast<std::int16_t>(sim->result);
    }

    void check_reference(std::int16_t a, std::int16_t b) {
        const std::int32_t product = static_cast<std::int32_t>(a) * b;
        const auto expected = PQCLEAN_MLKEM512_CLEAN_montgomery_reduce(product);
        ASSERT_EQ(multiply(a, b), expected) << "a=" << a << ", b=" << b;
    }
};

TEST_F(ModqTest, MultipliesByFirstNttTwiddleFactor) {
    EXPECT_EQ(multiply(-758, 2), 129);
    EXPECT_EQ(multiply(-758, -2), -129);
    EXPECT_EQ(multiply(-758, 0), 0);
}

TEST_F(ModqTest, MatchesCReferenceForBoundaryInputs) {
    constexpr std::array<std::int16_t, 11> values{
        -8192, -3329, -3328, -758, -1, 0, 1, 758, 3328, 3329, 8192,
    };
    for (const auto a : values) {
        for (const auto b : values) {
            ASSERT_NO_FATAL_FAILURE(check_reference(a, b));
        }
    }
}

TEST_F(ModqTest, ReducesFullWidthCoefficientsAtTheLimitsOfTheReference) {
    // PQClean accepts products from -3329 * 32768 through 3329 * 32768 - 1.
    check_reference(-32768, 3329);
    check_reference(32767, 3329);
    check_reference(-3329, 32767);
    check_reference(-3328, -32768);
}

TEST_F(ModqTest, MatchesCReferenceForRandomCoefficients) {
    std::mt19937 random(3329);
    std::uniform_int_distribution<int> coefficient(-3328, 3328);
    for (int i = 0; i < 10'000; ++i) {
        const auto a = static_cast<std::int16_t>(coefficient(random));
        const auto b = static_cast<std::int16_t>(coefficient(random));
        ASSERT_NO_FATAL_FAILURE(check_reference(a, b));
    }
}

}  // namespace
