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

// The CPU is pipelined: an instruction writes its register in Write Back, several cycles
// after it is fetched, and the fetch PC can run ahead down a path a branch later discards.
// So instead of watching the fetch PC, the fixture follows each instruction from the Memory
// stage into Write Back and records when it retires (has written its result). Tests advance
// with tick() / step() rather than calling sim.tick() directly, so this tracking stays right.
class CpuTestbench : public ::testing::Test {
protected:
    static constexpr size_t MAX_CYCLES = 10'000;
    // Start a fresh CPU running verification/asm/<name>.S or verification/c/<name>.c
    // (or inline_asm, built as <name>), held in reset for one cycle.
    CpuSim& load_cpu(const std::string& name, const std::string& inline_asm = "") {
        std::string program_path = 
            (inline_asm != "") ? 
            Program::build_program(name, inline_asm) 
            : Program::program_path(name);
        
        sim_ = std::make_unique<CpuSim>(TestBench::Config{
            .program = program_path, .trace_path = current_test_trace_path()});
        program_name_ = name;
        reset_cpu();
        return *sim_;
    }

    // Hold the CPU in reset for one cycle; the pipeline empties and fetch restarts at IMEM_BASE.
    void reset_cpu() {
        reset(*sim_);
        in_writeback_ = 0;
        retired_pc_ = 0;
    }

    CpuView cpu() const { return CpuView(sim_->get()); }

    std::uint32_t label_pc(const std::string& label) const {
        return Program::symbol_address(program_name_, label);
    }

    // One clock cycle. Returns true if an instruction (not a bubble) retired during it.
    bool tick() {
        const auto entering_writeback = cpu().mem_stage_pc();
        sim_->tick();
        const bool retired = in_writeback_ != 0;
        if (retired) retired_pc_ = in_writeback_;
        in_writeback_ = entering_writeback;
        return retired;
    }

    // Run until the next instruction retires, so its result is in the register file.
    // Use this where a single-cycle CPU test would tick once per instruction.
    ::testing::AssertionResult step(std::size_t max_cycles = MAX_CYCLES) {
        for (std::size_t cycle = 0; cycle < max_cycles; ++cycle) {
            if (tick()) return ::testing::AssertionSuccess();
        }
        return ::testing::AssertionFailure() << "No instruction retired within " << max_cycles << " cycles";
    }

    // PC of the most recent instruction to retire (0 if none has since reset).
    std::uint32_t retired_pc() const { return retired_pc_; }

    // Run until the `_halt` loop retires, so every instruction before it has finished.
    std::size_t run_until_halt(std::size_t max_cycles = MAX_CYCLES) {
        const auto halt_pc = label_pc("_halt");
        for (std::size_t cycle = 0; cycle < max_cycles; cycle++) {
            if (tick() && retired_pc_ == halt_pc) return cycle;
        }

        ADD_FAILURE() << "No halt after " << max_cycles << " cycles, last retired pc = "
                      << hex32(retired_pc_) << ", fetch pc = " << hex32(cpu().pc());
        return max_cycles;
    }

    // Run until every instruction before `label` has retired and the instruction at `label` is
    // next to retire (returns at once if it already is). Registers then hold the values the
    // program has on reaching the label. Use with ASSERT_TRUE: run_to_label("next_light").
    ::testing::AssertionResult run_to_label(const std::string& label, std::size_t max_cycles = MAX_CYCLES) {
        const auto target = label_pc(label);
        for (std::size_t cycle = 0; cycle < max_cycles && in_writeback_ != target; ++cycle) {
            tick();
        }
        if (in_writeback_ == target) return ::testing::AssertionSuccess();
        return ::testing::AssertionFailure() << "Did not reach " << label << " at " << hex32(target)
            << " within " << max_cycles << " cycles, last retired pc = " << hex32(retired_pc_);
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
            << "  last retired pc: " << hex32(retired_pc_) << "\n\n" << cpu().dump_regs();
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
            << "register mismatches after pc = " << hex32(retired_pc_) << " retired:\n"
            << details << '\n' << cpu().dump_regs();
    }

private:
    std::string program_name_;
    std::unique_ptr<CpuSim> sim_;
    std::uint32_t in_writeback_ = 0;  // PC of the instruction in Write Back (0 = bubble)
    std::uint32_t retired_pc_ = 0;
};
