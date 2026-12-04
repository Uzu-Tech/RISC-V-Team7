#pragma once

#include "Vdut.h"
#include "Vdut___024root.h"
#include "gtest/gtest.h"
#include "test_bench.hpp"
#include "program.hpp"
#include <cstddef>
#include <cstdint>
#include <iomanip>
#include <sstream>
#include <string_view>
#include <vector>
#include "riscv.hpp"

#define EXPECT_REG(name, expected) EXPECT_PRED_FORMAT2(reg_equals, name, expected)
#define ASSERT_REG(name, expected) ASSERT_PRED_FORMAT2(reg_equals, name, expected)

#define EXPECT_REGS(reg_asserts) EXPECT_PRED_FORMAT1(regs_equals, reg_asserts)
#define ASSERT_REGS(reg_asserts) ASSERT_PRED_FORMAT1(regs_equals, reg_asserts)

struct Register {
    std::string name;
    int64_t value;
};

inline std::string hex32(std::uint32_t value) {
    std::ostringstream out;
    out << "0x" << std::uppercase << std::hex << std::setfill('0') << std::setw(8) << value;
    return out.str();
}

class CpuView {
public:
    static constexpr uint32_t IMEM_BASE = 0xBFC0'0000;

    explicit CpuView(const Vdut& m) : r_(*m.rootp) {}

    uint32_t pc() const { return r_.top__DOT__PC; }

    uint32_t reg(unsigned i) const { return r_.top__DOT__u_regfile__DOT__registers[i]; }
    uint32_t reg(std::string_view name) const { return reg(RISCV::reg_index(name)); }

    std::string dump_regs() const {
        std::ostringstream out;
        for (unsigned i = 0; i < 32; ++i) {
            const auto value = reg(i);
            out << 'x' << std::left << std::setw(2) << i << ' '
                << std::setw(4) << RISCV::ABI_NAMES[i] << " = "
                << hex32(value) << " (" << int32_t(value) << ")\n";
        }
        return out.str();
    }

    uint32_t imem_word(uint32_t addr) const {
        const auto& instr_mem = r_.top__DOT__u_instr_mem__DOT__mem;
        uint32_t word = 0;
        for (unsigned i = 0; i < 4; ++i)
            word |= uint32_t(get_byte(instr_mem, addr + i, IMEM_BASE)) << (8 * i);
        return word;
    }

private:
    const Vdut___024root& r_;

    uint8_t get_byte(const auto& arr, uint32_t addr, uint32_t base = 0) const {
        // Verilator stores arrays from index 0, so subtract the declared low bound
        return arr[addr - base];
    }
};

class CpuTestbench : public ::testing::Test {
protected:
    static constexpr size_t MAX_CYCLES = 10'000;
    // Start a fresh CPU running testbench/asm/<name>.S or testbench/c/<name>.c, held in reset for one cycle.
    TestBench::Simulator<Vdut>& load_cpu(const std::string& name, const std::string& inline_asm = "") {
        std::string program_path = 
            (inline_asm != "") ? 
            Program::build_program(name, inline_asm) 
            : Program::program_path(name);
        
        sim_ = std::make_unique<TestBench::Simulator<Vdut>>(TestBench::Config{.program = program_path});
        program_name_ = name;
        auto& sim = *sim_;

        sim->rst = 1;
        sim.tick();
        sim->rst = 0;
        sim.eval();
        return sim;
    }

    CpuView cpu() const { return CpuView(sim_->get()); }

    std::uint32_t label_pc(const std::string& label) const {
        return Program::symbol_address(program_name_, label);
    }

    std::size_t run_until_halt(std::size_t max_cycles = MAX_CYCLES) {
        auto& sim = *sim_;
        const auto halt_pc = label_pc("_halt_loop");
        auto last_pc = cpu().pc();
        for (std::size_t cycle = 0; cycle < max_cycles; cycle++) {
            sim.tick();
            if (cpu().pc() == last_pc) {
                EXPECT_EQ(last_pc, halt_pc) << "CPU stopped at " << hex32(last_pc)
                    << ", expected _halt_loop at " << hex32(halt_pc);
                EXPECT_REG("t6", 1);
                return cycle;
            }
            last_pc = cpu().pc();
        }

        ADD_FAILURE() << "No halt after " << max_cycles << " cycles, pc = " << hex32(cpu().pc());
        return max_cycles;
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
            << "  pc:       " << hex32(cpu().pc()) << "\n\n" << cpu().dump_regs();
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
            << "register mismatches at pc = " << hex32(cpu().pc()) << ":\n"
            << details << '\n' << cpu().dump_regs();
    }

private:
    std::string program_name_;
    std::unique_ptr<TestBench::Simulator<Vdut>> sim_;
};
