#include <array>
#include <cstdint>

#include "gtest/gtest.h"
#include "simulator.hpp"
#include "Vdut.h"

namespace {

enum KeccakOp { Idle, Write, Read, Round, Xor, Clear, Permute };
using Lanes = std::array<std::uint64_t, 25>;

// XKCP Keccak-f[1600] vectors. Start at zero, then permute the result again.
// https://github.com/XKCP/XKCP/blob/master/tests/TestVectors/KeccakF-1600-IntermediateValues.txt
constexpr Lanes once{
    0xf1258f7940e1dde7, 0x84d5ccf933c0478a, 0xd598261ea65aa9ee, 0xbd1547306f80494d, 0x8b284e056253d057,
    0xff97a42d7f8e6fd4, 0x90fee5a0a44647c4, 0x8c5bda0cd6192e76, 0xad30a6f71b19059c, 0x30935ab7d08ffc64,
    0xeb5aa93f2317d635, 0xa9a6e6260d712103, 0x81a57c16dbcf555f, 0x43b831cd0347c826, 0x01f22f1a11a5569f,
    0x05e5635a21d9ae61, 0x64befef28cc970f2, 0x613670957bc46611, 0xb87c5a554fd00ecb, 0x8c3ee88a1ccf32c8,
    0x940c7922ae3a2614, 0x1841f924a2c509e4, 0x16f53526e70465c2, 0x75f644e97f30a13b, 0xeaf1ff7b5ceca249,
};

constexpr Lanes twice{
    0x2d5c954df96ecb3c, 0x6a332cd07057b56d, 0x093d8d1270d76b6c, 0x8a20d9b25569d094, 0x4f9c4f99e5e7f156,
    0xf957b9a2da65fb38, 0x85773dae1275af0d, 0xfaf4f247c3d810f7, 0x1f1b9ee6f79a8759, 0xe4fecc0fee98b425,
    0x68ce61b6b9ce68a1, 0xdeea66c4ba8f974f, 0x33c43d836eafb1f5, 0xe00654042719dbd9, 0x7cf8a9f009831265,
    0xfd5449a6bf174743, 0x97ddad33d8994b40, 0x48ead5fc5d0be774, 0xe3b8c8ee55b7b03c, 0x91a0226e649e42e9,
    0x900e3129e7badd7b, 0x202a9ec5faa3cce8, 0x5b3402464e1c3db6, 0x609f4e62a44c1059, 0x20d06cd26a8fbf5c,
};

class KeccakTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim;

    void SetUp() override {
        sim->valid = 0;
        sim->op = Idle;
        sim->rst = 1;
        sim.tick();
        sim->rst = 0;
    }

    void step(KeccakOp op, std::uint32_t index, std::uint32_t word = 0, bool valid = true) {
        sim->valid = valid;
        sim->op = op;
        sim->index = index;
        sim->write_word = word;
        sim.tick();
    }

    std::uint32_t read(std::uint32_t index) {
        sim->op = Read;
        sim->index = index;
        sim.eval();
        return sim->read_word;
    }

    void permute() {
        for (unsigned round = 0; round < 24; ++round) {
            step(Round, round);
        }
    }

    void expect_state(const Lanes& expected) {
        for (unsigned lane = 0; lane < expected.size(); ++lane) {
            const std::uint64_t low = read(2 * lane);
            const std::uint64_t high = read(2 * lane + 1);
            EXPECT_EQ(low | (high << 32), expected[lane]) << "lane " << lane;
        }
    }
};

TEST_F(KeccakTest, IndividualRoundsMatchTheZeroStateVector) {
    permute();
    expect_state(once);
}

TEST_F(KeccakTest, LoadsBothHalvesOfEveryLane) {
    for (unsigned lane = 0; lane < once.size(); ++lane) {
        step(Write, 2 * lane, static_cast<std::uint32_t>(once[lane]));
        step(Write, 2 * lane + 1, static_cast<std::uint32_t>(once[lane] >> 32));
    }
    expect_state(once);
    permute();
    expect_state(twice);
}

TEST_F(KeccakTest, InvalidCommandsAndOutOfRangeIndicesPreserveState) {
    step(Write, 49, 0x12345678);
    step(Write, 49, 0, false);
    step(Write, 50, 0xdeadbeef);
    // Dropping any upper address bit would alias this write onto the last word.
    for (unsigned bit = 6; bit < 32; ++bit) {
        const auto alias = 49u | (1u << bit);
        step(Write, alias, 0);
        EXPECT_EQ(read(alias), 0u) << "address bit " << bit;
        ASSERT_EQ(read(49), 0x12345678u) << "address bit " << bit;
    }
    step(Round, 0, 0, false);
    step(Round, 24);      // First invalid round.
    step(Round, 32);      // Same low bits as round zero, outside the permutation.
    EXPECT_EQ(read(48), 0u);
    EXPECT_EQ(read(49), 0x12345678u);
    EXPECT_EQ(read(50), 0u);
    EXPECT_EQ(read(0), 0u);
}

TEST_F(KeccakTest, FullPermutationHoldsExecuteForTheFirst23Rounds) {
    for (const Lanes* expected : {&once, &twice}) {
        for (unsigned round = 0; round < 24; ++round) {
            sim->valid = 1;
            sim->op = Permute;
            sim.eval();
            ASSERT_EQ(sim->stall, round < 23) << "round " << round;
            sim.tick();
        }
        expect_state(*expected);
    }
}

TEST_F(KeccakTest, ResetRestartsAnUnfinishedPermutationAtRoundZero) {
    for (int i = 0; i < 7; ++i) step(Permute, 0);
    sim->rst = 1;
    sim.tick();
    sim->rst = 0;
    expect_state({});
    for (int i = 0; i < 24; ++i) step(Permute, 0);
    expect_state(once);
}

TEST_F(KeccakTest, AbsorbsOneWordAndClearsOnlyOnAValidCommand) {
    step(Write, 49, 0xf0);
    step(Xor, 49, 0xff);
    step(Xor, 113, 1);
    step(Clear, 0, 0, false);
    step(Permute, 0, 0, false);
    EXPECT_EQ(read(49), 0x0fu);
    EXPECT_EQ(read(48), 0u);
    step(Clear, 0);
    expect_state({});
}

}  