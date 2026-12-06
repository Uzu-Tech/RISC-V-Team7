#include "simulator.hpp"
#include "waves.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"

// Must match mem_size_t in rtl/types.sv
enum MemSize : unsigned { BYTE = 0, HALF_WORD = 1, WORD = 2, INVALID = 3 };

class LoadStoreTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{{.trace_path = current_test_trace_path()}};

    void SetUp() override {
        sim->mem_size = BYTE;
        sim->mem_signed = 0;
        sim->read_data = 0;
        sim->store_data = 0;
        sim->mem_write = 0;
        sim.eval();
    }

    void set_op(MemSize size, bool is_signed) {
        sim->mem_size = size;
        sim->mem_signed = is_signed;
    }
};

TEST_F(LoadStoreTest, SignedByteLoadsUseBitSevenAsTheSign) {
    set_op(BYTE, true); // LB
    const uint32_t inputs[] = {0x12340000u, 0x1234007Fu, 0x12340080u, 0x123400FFu};
    const uint32_t expected[] = {0u, 0x7Fu, 0xFFFFFF80u, 0xFFFFFFFFu};
    for (unsigned i = 0; i < 4; ++i) {
        sim->read_data = inputs[i];
        sim.eval();
        EXPECT_EQ(sim->load_data, expected[i]) << "case " << i;
    }
}

TEST_F(LoadStoreTest, SignedHalfwordLoadsUseBitFifteenAsTheSign) {
    set_op(HALF_WORD, true); // LH
    const uint32_t inputs[] = {0xABCD0000u, 0xABCD7FFFu, 0xABCD8000u, 0xABCDFFFFu};
    const uint32_t expected[] = {0u, 0x7FFFu, 0xFFFF8000u, 0xFFFFFFFFu};
    for (unsigned i = 0; i < 4; ++i) {
        sim->read_data = inputs[i];
        sim.eval();
        EXPECT_EQ(sim->load_data, expected[i]) << "case " << i;
    }
}

TEST_F(LoadStoreTest, UnsignedLoadsFillUpperBitsWithZero) {
    sim->read_data = 0xABCD80FFu;
    set_op(BYTE, false); // LBU
    sim.eval();
    EXPECT_EQ(sim->load_data, 0x000000FFu);

    set_op(HALF_WORD, false); // LHU
    sim.eval();
    EXPECT_EQ(sim->load_data, 0x000080FFu);
}

TEST_F(LoadStoreTest, WordLoadsKeepAllBits) {
    for (bool is_signed : {false, true}) {
        set_op(WORD, is_signed); // LW (signedness is irrelevant)
        for (uint32_t value : {0u, 0x12345678u, 0x80000000u, 0xFFFFFFFFu}) {
            sim->read_data = value;
            sim.eval();
            EXPECT_EQ(sim->load_data, value);
        }
    }
}

TEST_F(LoadStoreTest, StoresSelectTheRightNumberOfBytes) {
    sim->mem_write = 1;
    sim->store_data = 0xAABBCCDDu;
    const MemSize sizes[] = {BYTE, HALF_WORD, WORD}; // SB, SH, SW
    const unsigned masks[] = {0b0001, 0b0011, 0b1111};
    for (unsigned i = 0; i < 3; ++i) {
        set_op(sizes[i], false);
        sim.eval();
        EXPECT_EQ(sim->byte_enable, masks[i]);
        EXPECT_EQ(sim->write_data, 0xAABBCCDDu);
    }
}

TEST_F(LoadStoreTest, DisablingStoresClearsTheByteMask) {
    for (MemSize size : {BYTE, HALF_WORD, WORD}) {
        set_op(size, false);
        sim->mem_write = 1;
        sim.eval();
        EXPECT_NE(sim->byte_enable, 0u);

        sim->mem_write = 0;
        sim.eval();
        EXPECT_EQ(sim->byte_enable, 0u);
    }
}

TEST_F(LoadStoreTest, InvalidSizeUsesDefaultOutputs) {
    sim->read_data = 0xFFFFFFFFu;
    sim->mem_write = 1;
    for (bool is_signed : {false, true}) {
        set_op(INVALID, is_signed);
        sim.eval();
        EXPECT_EQ(sim->load_data, 0u);
        EXPECT_EQ(sim->byte_enable, 0u);
    }
}
