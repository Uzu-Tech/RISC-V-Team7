#pragma once

// Helpers for simulating the whole CPU (rtl/top.sv verilated with PREFIX Vdut).
// No GoogleTest dependency, so the testbenches and the Vbuddy runner share it.

#include <cstdint>
#include <iomanip>
#include <sstream>
#include <string>
#include <string_view>

#include "Vdut.h"
#include "Vdut___024root.h"
#include "riscv.hpp"
#include "simulator.hpp"

using CpuSim = TestBench::Simulator<Vdut>;

inline std::string hex32(std::uint32_t value) {
    std::ostringstream out;
    out << "0x" << std::uppercase << std::hex << std::setfill('0') << std::setw(8) << value;
    return out.str();
}

// Hold the CPU in reset for one cycle, leaving the PC at the start of instruction memory.
inline void reset(CpuSim& sim) {
    sim->rst = 1;
    sim.tick();
    sim->rst = 0;
    sim.eval();
}

// Read-only view of internal CPU state (signals marked verilator public_flat_rd).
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
            word |= uint32_t(instr_mem[addr + i - IMEM_BASE]) << (8 * i);  // array starts at index 0
        return word;
    }

private:
    const Vdut___024root& r_;
};
