// The given F1 lights (tb/f1/f1.S) and reference pdf (tb/reference/pdf.s) programs, run to the
// end and checked against what they should display.

#include <array>
#include <cstdint>
#include <fstream>
#include <string>
#include <vector>

#include "cpu_testbench.hpp"

class GivenPrograms : public CpuTestbench {
protected:
    static constexpr std::size_t LONG_RUN = 1'000'000;
};

// The lights come on one at a time (a0 = 1, 3, 7, ..., 255), then all go off together.
// Each light runs the same delay loop, so each one stays on for the same number of cycles.
TEST_F(GivenPrograms, F1LightsComeOnInOrderThenGoOff) {
    load_given_program("f1");
    const std::vector<std::uint32_t> expected = {1, 3, 7, 15, 31, 63, 127, 255, 0};

    std::vector<std::uint32_t> lights;
    std::vector<std::uint64_t> changed_at;
    std::uint32_t last = cpu().reg("a0");
    for (std::size_t cycle = 0; cycle < LONG_RUN && lights.size() < expected.size(); ++cycle) {
        tick();
        const std::uint32_t a0 = cpu().reg("a0");
        if (a0 != last) {
            lights.push_back(a0);
            changed_at.push_back(cycle);
            last = a0;
        }
    }
    ASSERT_EQ(lights, expected);

    const auto step = changed_at[1] - changed_at[0];
    for (std::size_t i = 2; i < 8; ++i)
        EXPECT_EQ(changed_at[i] - changed_at[i - 1], step) << "light " << i + 1;
}

// The pdf program counts each data byte into one of 256 bins until a bin reaches 200, then
// display loads each bin into a0 in turn. Every bin the CPU displays must match the same
// count done here in C++.
class PdfProgram : public GivenPrograms, public ::testing::WithParamInterface<std::string> {
protected:
    static std::array<std::uint32_t, 256> expected_bins(const std::string& mem_file) {
        std::ifstream in(mem_file);
        EXPECT_TRUE(in) << "cannot read " << mem_file;
        std::array<std::uint32_t, 256> bins{};
        for (std::string byte; in >> byte;)
            if (++bins[std::stoul(byte, nullptr, 16)] == 200) break;
        return bins;
    }
};

TEST_P(PdfProgram, DisplaysEveryBinOfTheDistribution) {
    const std::string mem_file = std::string(SOURCE_DIR "/tb/reference/") + GetParam() + ".mem";
    const auto bins = expected_bins(mem_file);

    load_given_program("pdf", mem_file);
    ASSERT_TRUE(run_to_label("display", LONG_RUN));

    // display's loop starts with the LBU that loads one bin into a0. Read a0 as it retires:
    // the CPU is pipelined, so a0 changes a few cycles after the load is fetched.
    const auto load_bin = label_pc("_loop3");
    for (std::size_t bin = 0; bin < 255; ++bin) {
        ASSERT_TRUE(run_to_label("_loop3", 100)) << "bin " << bin;
        ASSERT_TRUE(step());
        ASSERT_EQ(retired_pc(), load_bin);
        EXPECT_EQ(cpu().reg("a0"), bins[bin]) << "bin " << bin;
    }
}

INSTANTIATE_TEST_SUITE_P(Distributions, PdfProgram, ::testing::Values("gaussian", "noisy", "triangle"));
