#pragma once

// GoogleTest fixture for whole-CPU tests. The simulation helpers it builds on
// (CpuView, reset, Program::*) live in include/ so the Vbuddy runner can use them too.

#include <cstddef>
#include <cstdint>
#include <iomanip>
#include <memory>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#include "gtest/gtest.h"
#include "cpu.hpp"
#include "program.hpp"

#define EXPECT_REG(name, expected) EXPECT_PRED_FORMAT2(reg_equals, name, expected)
#define ASSERT_REG(name, expected) ASSERT_PRED_FORMAT2(reg_equals, name, expected)

#define EXPECT_REGS(reg_asserts) EXPECT_PRED_FORMAT1(regs_equals, reg_asserts)
#define ASSERT_REGS(reg_asserts) ASSERT_PRED_FORMAT1(regs_equals, reg_asserts)

struct Register {
    std::string name;
    int64_t value;
};

// build/waves/<module>/<Suite>.<Test>.fst for the running test.
inline std::string current_test_trace_path() {
    const auto* info = ::testing::UnitTest::GetInstance()->current_test_info();
    if (!info) return {};
    return std::string(WAVES_DIR "/") + info->test_suite_name() + "." + info->name() + ".fst";
}

// The running and retire tracking is CpuRunner (include/cpu.hpp, shared with bench/ and vbuddy/);
// this fixture adds GoogleTest failure messages and register assertions on top.
class CpuTestbench : public ::testing::Test {
protected:
    static constexpr size_t MAX_CYCLES = 10'000;
    // Start a fresh CPU running verification/asm/<name>.S or verification/c/<name>.c
    // (or inline_asm, built as <name>), held in reset for one cycle.
    CpuSim& load_cpu(const std::string& name, const std::string& inline_asm = "") {
        runner_ = std::make_unique<CpuRunner>(name, TestBench::Config{
            .program = inline_asm.empty() ? "" : Program::build_program(name, inline_asm),
            .trace_path = current_test_trace_path()});
        return runner_->sim();
    }

    // Start a fresh CPU running one of the given programs (tb/f1/f1.S, tb/reference/pdf.s), with
    // `data` loaded at 0x10000. No waveform: these runs are hundreds of thousands of cycles.
    CpuSim& load_given_program(const std::string& name, const std::string& data = "") {
        runner_ = std::make_unique<CpuRunner>(name, TestBench::Config{.data = data});
        return runner_->sim();
    }

    void reset_cpu() { runner_->reset(); }
    CpuView cpu() const { return runner_->view(); }
    std::uint32_t label_pc(const std::string& label) const { return runner_->label_pc(label); }
    std::uint32_t retired_pc() const { return runner_->retired_pc(); }

    // One clock cycle. Returns true if an instruction (not a bubble) retired during it.
    bool tick() { return runner_->tick(); }

    // Run until the next instruction retires, so its result is in the register file.
    // Use this where a single-cycle CPU test would tick once per instruction.
    ::testing::AssertionResult step(std::size_t max_cycles = MAX_CYCLES) {
        if (runner_->step(max_cycles)) return ::testing::AssertionSuccess();
        return ::testing::AssertionFailure() << "No instruction retired within " << max_cycles << " cycles";
    }

    // Run until the `_halt` loop retires, so every instruction before it has finished.
    void run_until_halt(std::size_t max_cycles = MAX_CYCLES) {
        if (!runner_->run_until_halt(max_cycles))
            ADD_FAILURE() << "No halt after " << max_cycles << " cycles, last retired pc = "
                          << hex32(retired_pc()) << ", fetch pc = " << hex32(cpu().pc());
    }

    // Run until every instruction before `label` has retired and the instruction at `label` is
    // next to retire (returns at once if it already is). Registers then hold the values the
    // program has on reaching the label. Use with ASSERT_TRUE: run_to_label("next_light").
    ::testing::AssertionResult run_to_label(const std::string& label, std::size_t max_cycles = MAX_CYCLES) {
        if (runner_->run_to_label(label, max_cycles)) return ::testing::AssertionSuccess();
        return ::testing::AssertionFailure() << "Did not reach " << label << " at " << hex32(label_pc(label))
            << " within " << max_cycles << " cycles, last retired pc = " << hex32(retired_pc());
    }

    ::testing::AssertionResult reg_equals(const char*, const char*, std::string_view name, std::int64_t expected) const {
        const auto idx = RISCV::reg_index(name);
        const uint32_t u_expected = static_cast<uint32_t>(expected);
        const uint32_t actual = cpu().reg(name);

        if (actual == u_expected) return ::testing::AssertionSuccess();

        return ::testing::AssertionFailure()
            << "register " << name << " (x" << idx << ")\n"
            << "  actual:   " << hex32(actual) << " (" << int32_t(actual) << ")\n"
            << "  expected: " << hex32(u_expected) << " (" << int32_t(u_expected) << ")\n"
            << "  last retired pc: " << hex32(retired_pc()) << "\n\n" << cpu().dump_regs();
    }

    ::testing::AssertionResult regs_equals(const char*, const std::vector<Register>& registers) const {
        std::ostringstream mismatches;
        for (const auto& [reg_name, value] : registers) {
            const uint32_t u_expected = static_cast<uint32_t>(value);
            const uint32_t actual  = cpu().reg(reg_name);
            if (actual != u_expected)
                mismatches << "  " << std::left << std::setw(4) << reg_name
                           << " (x" << std::setw(2) << RISCV::reg_index(reg_name)
                           << ") actual " << hex32(actual) << " (" << int32_t(actual)
                           << "), expected " << hex32(u_expected) << " (" << int32_t(u_expected) << ")\n";
        }
        
        const auto details = mismatches.str();
        if (details.empty()) return ::testing::AssertionSuccess();

        return ::testing::AssertionFailure()
            << "register mismatches after pc = " << hex32(retired_pc()) << " retired:\n"
            << details << '\n' << cpu().dump_regs();
    }

private:
    std::unique_ptr<CpuRunner> runner_;
};
