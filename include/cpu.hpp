#pragma once

// Helpers for simulating the whole CPU (rtl/top.sv). No GoogleTest dependency, so the
// testbenches, bench and Vbuddy runner share it.
//
// The helpers are templates on the Verilated model class, so one program can hold several CPU
// models (bench/bench_cpu.cpp builds one per branch predictor). Code built against the usual
// model (PREFIX Vdut, see add_rtl_model in CMakeLists.txt) uses the aliases at the bottom:
// CpuSim, CpuView and CpuRunner.

#include <cstdint>
#include <iomanip>
#include <memory>
#include <sstream>
#include <string>
#include <string_view>
#include <type_traits>
#include <utility>

#include "program.hpp"
#include "riscv.hpp"
#include "simulator.hpp"

inline std::string hex32(std::uint32_t value) {
    std::ostringstream out;
    out << "0x" << std::uppercase << std::hex << std::setfill('0') << std::setw(8) << value;
    return out.str();
}

// Hold the CPU in reset for one cycle, leaving the PC at the start of instruction memory.
template <typename Model>
void reset(TestBench::Simulator<Model>& sim) {
    sim->rst = 1;
    sim.tick();
    sim->rst = 0;
    sim.eval();
}

struct Perf {
    std::uint64_t cycles;
    std::uint32_t instrs_retired, branches, mispredicts, stalls;
};

struct Metrics {
    double cpi;            // average clock cycles per completed instruction
    double branch_acc;     // fraction of branches/jumps where Fetch took the right path
    double stall_cpi;      // CPI lost to load-use stalls
    double flush_cpi;      // CPI lost to wrong-path instructions after taken branches/jumps
};

// Read-only view of internal CPU state (signals marked verilator public_flat_rd).
template <typename Model>
class CpuViewOf {
    // The model's internal state class, e.g. Vdut___024root for Model = Vdut.
    using Root = std::remove_cvref_t<decltype(*std::declval<const Model&>().rootp)>;

public:
    static constexpr uint32_t IMEM_BASE = 0xBFC0'0000;

    explicit CpuViewOf(const Model& m) : r_(*m.rootp) {}

    // Fetch PC: the next instruction to be fetched (it may be on a path a branch later discards).
    uint32_t pc() const { return r_.top__DOT__pc; }

    // The instruction in Write Back: when retire_valid() is true it is a real instruction (not a
    // bubble) and its register write lands on the next clock edge. Flushed instructions never
    // get this far, so these PCs are exactly the path the program takes.
    bool retire_valid() const { return r_.top__DOT__retire_valid; }
    uint32_t retire_pc() const { return r_.top__DOT__retire_pc; }
    // True if the instruction at `pc` is in Write Back, retiring on the next tick.
    bool retiring(uint32_t pc) const { return retire_valid() && retire_pc() == pc; }

    uint32_t reg(unsigned i) const { return r_.top__DOT__u_decode__DOT__u_regfile__DOT__registers[i]; }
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

    Perf perf() const {
        return {r_.top__DOT__u_perf_counter__DOT__cycles,   r_.top__DOT__u_perf_counter__DOT__instrs_retired,
                r_.top__DOT__u_perf_counter__DOT__branches, r_.top__DOT__u_perf_counter__DOT__mispredicts,
                r_.top__DOT__u_perf_counter__DOT__stalls};
    }

    Metrics metrics() {
        Perf p = perf();
        auto ratio = [](double a, double b) { return b > 0 ? a / b : 0.0; };   // no divide-by-zero
        return {
            .cpi        = ratio(p.cycles, p.instrs_retired),
            .branch_acc = 1.0 - ratio(p.mispredicts, p.branches),
            .stall_cpi  = ratio(p.stalls, p.instrs_retired),
            .flush_cpi  = ratio(2.0 * p.mispredicts, p.instrs_retired),
        };
    }

private:
    const Root& r_;
};

// Runs a program on the CPU and follows each instruction as it retires (writes its result).
// The CPU is pipelined: the fetch PC runs ahead of the instruction writing back, and can go
// down a path a branch later discards, so progress is tracked in Write Back instead.
// Advance with tick() / step() / run_to_label() rather than sim().tick(), so retired_pc() stays right.
// Shared by the testbenches (verification/tests/top/cpu_testbench.hpp), bench and Vbuddy runner.
template <typename Model>
class CpuRunnerOf {
public:
    using Sim = TestBench::Simulator<Model>;
    using View = CpuViewOf<Model>;

    // Runs build/programs/<program>/ unless config.program gives another hex file (e.g. one from
    // Program::build_program). Starts held in reset for one cycle.
    explicit CpuRunnerOf(std::string program, TestBench::Config config = {})
        : program_(std::move(program)) {
        if (config.program.empty()) config.program = Program::program_path(program_);
        sim_ = std::make_unique<Sim>(config);
        reset();
    }

    Sim& sim() { return *sim_; }
    View view() const { return View(sim_->get()); }

    // Hold the CPU in reset for one cycle; the pipeline empties and fetch restarts at IMEM_BASE.
    void reset() {
        ::reset(*sim_);
        retired_pc_ = 0;
    }

    // One clock cycle. Returns true if an instruction (not a bubble) retired during it.
    bool tick() {
        const auto cpu = view();
        const bool retiring = cpu.retire_valid();
        const auto pc = cpu.retire_pc();
        sim_->tick();
        if (retiring) retired_pc_ = pc;
        return retiring;
    }

    // Run until the next instruction retires, so its result is in the register file.
    bool step(std::size_t max_cycles) {
        for (std::size_t cycle = 0; cycle < max_cycles; ++cycle)
            if (tick()) return true;
        return false;
    }

    // PC of the most recent instruction to retire (0 if none has since reset).
    uint32_t retired_pc() const { return retired_pc_; }

    uint32_t label_pc(const std::string& label) const { return Program::symbol_address(program_, label); }

    // Run until the instruction at `label` is next to retire, for the `times`-th time (counting
    // now if it already is). Every instruction before it has retired, so registers hold the
    // values the program has on reaching the label. False if max_cycles pass first.
    bool run_to_label(const std::string& label, std::size_t max_cycles, unsigned times = 1) {
        const auto target = label_pc(label);
        const auto limit = sim_->cycles() + max_cycles;
        for (unsigned seen = 0;; tick()) {
            if (view().retiring(target) && ++seen == times) return true;
            if (sim_->cycles() >= limit) return false;
        }
    }

    // Run until the `_halt` loop (verification/runtime/halt.S) retires, so the program has finished.
    bool run_until_halt(std::size_t max_cycles) {
        if (!run_to_label("_halt", max_cycles)) return false;
        tick();
        return true;
    }

private:
    std::string program_;
    std::unique_ptr<Sim> sim_;
    uint32_t retired_pc_ = 0;
};

// The usual CPU model. A target that links one (e.g. top_model) has Vdut.h on its include path.
#if __has_include("Vdut.h")
#include "Vdut.h"
#include "Vdut___024root.h"

using CpuSim = TestBench::Simulator<Vdut>;
using CpuView = CpuViewOf<Vdut>;
using CpuRunner = CpuRunnerOf<Vdut>;
#endif
