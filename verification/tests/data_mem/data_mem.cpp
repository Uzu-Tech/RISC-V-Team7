#include "simulator.hpp"
#include "waves.hpp"
#include "Vdut.h"
#include "gtest/gtest.h"

class DataMemTest : public ::testing::Test {
protected:
    TestBench::Simulator<Vdut> sim{{.trace_path = current_test_trace_path()}};

    void SetUp() override {
        sim->clk = 0;
        sim->byte_enable = 0;
        sim->addr = 0;
        sim->write_data = 0;
        sim.eval();
    }

    void write(uint32_t addr, uint32_t value, unsigned mask = 0b1111) {
        sim->addr = addr;
        sim->write_data = value;
        sim->byte_enable = mask;
        sim.tick();
        sim->byte_enable = 0;
        sim.eval();
    }

    uint32_t read(uint32_t addr) {
        sim->addr = addr;
        sim.eval();
        return sim->read_data;
    }
};

TEST_F(DataMemTest, StoresAndReadsAWord) {
    write(16, 0x11223344u);
    EXPECT_EQ(read(16), 0x11223344u);
}

TEST_F(DataMemTest, KeepsDifferentAddressesSeparate) {
    write(16, 0x11223344u);
    write(32, 0xAABBCCDDu);
    EXPECT_EQ(read(16), 0x11223344u);
    EXPECT_EQ(read(32), 0xAABBCCDDu);
}

TEST_F(DataMemTest, DoesNotWriteWhenDisabled) {
    write(16, 0x11223344u);
    sim->write_data = 0xFFFFFFFFu;
    sim->byte_enable = 0; // no byte enables means no write
    sim.tick();
    EXPECT_EQ(read(16), 0x11223344u);
}

TEST_F(DataMemTest, WaitsForRisingClockEdge) {
    write(16, 0x11223344u);

    // The previous tick left clk high. Changing data must not write yet.
    sim->byte_enable = 0b1111;
    sim->write_data = 0xAABBCCDDu;
    sim.eval();
    EXPECT_EQ(sim->read_data, 0x11223344u);

    sim->clk = 0;
    sim.eval();
    EXPECT_EQ(sim->read_data, 0x11223344u);

    sim.tick();
    EXPECT_EQ(sim->read_data, 0xAABBCCDDu);
}

TEST_F(DataMemTest, OnlyChangesEnabledBytes) {
    // Check all 16 masks, restoring the original word each time.
    for (unsigned mask = 0; mask < 16; ++mask) {
        write(16, 0x11223344u);
        write(16, 0xAABBCCDDu, mask);

        uint32_t expected = 0x11223344u;
        for (unsigned byte = 0; byte < 4; ++byte) {
            if (mask & (1u << byte)) {
                const uint32_t bits = 0xFFu << (8 * byte);
                expected = (expected & ~bits) | (0xAABBCCDDu & bits);
            }
        }
        EXPECT_EQ(read(16), expected) << "byte_enable = " << mask;
    }
}

TEST_F(DataMemTest, ReadsOverlappingBytesWithoutAClockEdge) {
    write(16, 0x11223344u);
    write(20, 0x55667788u);
    EXPECT_EQ(read(17), 0x88112233u);
    EXPECT_EQ(read(18), 0x77881122u);
}

TEST_F(DataMemTest, ByteStoreAtOffsetPreservesNeighbours) {
    write(16, 0x11223344u);
    write(20, 0x55667788u);
    write(17, 0xDEADBE80u, 0b0001);
    EXPECT_EQ(read(16), 0x11228044u);
    EXPECT_EQ(read(20), 0x55667788u);
}

TEST_F(DataMemTest, ReadsAndWritesAtMemoryBoundaries) {
    write(0, 0x01234567u);
    write(131068, 0x89ABCDEFu);
    EXPECT_EQ(read(0), 0x01234567u);
    EXPECT_EQ(read(131068), 0x89ABCDEFu);
}
