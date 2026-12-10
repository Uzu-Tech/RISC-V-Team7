#include <array>
#include <cstdint>
#include <random>

#include "gtest/gtest.h"
#include "simulator.hpp"
#include "Vdut.h"

namespace {

class MultiplyTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim;

    void check(std::uint32_t a, std::uint32_t b) {
        const std::int64_t signed_a = static_cast<std::int32_t>(a);
        const std::int64_t signed_b = static_cast<std::int32_t>(b);
        const std::uint64_t unsigned_product = static_cast<std::uint64_t>(a) * b;
        const auto signed_product = static_cast<std::uint64_t>(signed_a * signed_b);
        const auto mixed_product = static_cast<std::uint64_t>(signed_a * static_cast<std::int64_t>(b));

        const std::array<std::uint32_t, 4> expected{
            static_cast<std::uint32_t>(unsigned_product),
            static_cast<std::uint32_t>(signed_product >> 32),
            static_cast<std::uint32_t>(mixed_product >> 32),
            static_cast<std::uint32_t>(unsigned_product >> 32),
        };

        sim->a = a;
        sim->b = b;
        for (unsigned funct3 = 0; funct3 < expected.size(); ++funct3) {
            sim->funct3 = funct3;
            sim.eval();
            ASSERT_EQ(sim->result, expected[funct3]) << "a=" << a << ", b=" << b << ", funct3=" << funct3;
        }
    }
};

TEST_F(MultiplyTest, MultipliesBoundaryOperands) {
    constexpr std::array<std::uint32_t, 7> operands{
        0, 1, 2, 0x7fffffffu, 0x80000000u, 0xfffffffeu, 0xffffffffu,
    };
    for (const auto a : operands) {
        for (const auto b : operands) {
            ASSERT_NO_FATAL_FAILURE(check(a, b));
        }
    }
}

TEST_F(MultiplyTest, MultipliesRandomOperands) {
    std::mt19937 random(0x52563332u);
    for (int i = 0; i < 10'000; ++i) {
        const auto a = static_cast<std::uint32_t>(random());
        const auto b = static_cast<std::uint32_t>(random());
        ASSERT_NO_FATAL_FAILURE(check(a, b));
    }
}

}  // namespace
