// Runs the CPU (rtl/top.sv) on the Vbuddy, using the same helpers as the testbenches (include/).
//
//   vbuddy_cpu f1 [clock_hz]
//       F1 starting lights (tb/f1/f1.S): a0[7:0] drives the neopixel bar and 7-segment display.
//       The default 830 Hz matches the delay constants in tb/f1/f1.S.
//       The Vbuddy flag (rotary button) drives the CPU's trigger input.
//
//   vbuddy_cpu pdf <data.mem>
//       Reference pdf program (tb/reference/pdf.s) with <data.mem> loaded at 0x10000.
//       Once build has finished, each bin value the display loop loads into a0 is plotted.
//
// Run from the folder containing vbuddy.cfg. Ctrl+C stops the simulation cleanly.

#include <bit>
#include <bitset>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>

#include "cpu.hpp"
#include "program.hpp"
#include "vbuddy.hpp"

namespace {

int run_f1(double clock_hz) {
    using clock = std::chrono::steady_clock;
    const auto poll_period = std::chrono::milliseconds(100);
    if (clock_hz <= 0.0 || !std::isfinite(clock_hz)) {
        throw std::invalid_argument("F1 clock rate must be positive and finite");
    }

    CpuSim sim({.program = Program::program_path("f1")});
    reset(sim);
    Vbuddy vbuddy(Vbuddy::SwitchMode::TOGGLE);
    vbuddy.header("F1 Lights");
    vbuddy.hex(0, 2);

    const CpuView cpu(sim.get());
    std::cout << "F1 lights running. Press Ctrl+C to stop." << std::endl;
    const auto start_cycle = sim.cycles();
    const auto start = clock::now();
    auto next_poll = start;
    auto last_change = start;
    auto last_change_cycle = start_cycle;
    std::uint8_t last_pattern = 0;
    while (!vbuddy.stop_requested()) {
        sim.tick();
        const auto pattern = static_cast<std::uint8_t>(sim->a0);
        if (pattern != last_pattern) {
            vbuddy.lights(pattern);
            const auto changed_at = clock::now();
            const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                changed_at - last_change);
            const std::string event = pattern == 0
                ? "All-on hold" : "Light " + std::to_string(std::popcount(pattern));
            // s1 selects the final hold length. t5 is the current inner-loop count.
            std::cout << event << " | " << elapsed.count() << " ms"
                      << " | " << sim.cycles() - last_change_cycle << " CPU cycles"
                      << " | a0=" << std::bitset<8>(pattern)
                      << " s1=" << cpu.reg("s1")
                      << " t5=" << cpu.reg("t5") << std::endl;

            last_pattern = pattern;
            last_change = changed_at;
            last_change_cycle = sim.cycles();
            vbuddy.hex(pattern, 2);
        }

        const auto now = clock::now();
        if (now >= next_poll) {  // USB round trips: only a few times a second
            sim->trigger = vbuddy.flag();
            vbuddy.cycle(static_cast<int>(sim.cycles()));
            next_poll = now + poll_period;
        }

        // Keep the simulated clock at clock_hz in real time.
        std::this_thread::sleep_until(start + std::chrono::duration_cast<clock::duration>(
            std::chrono::duration<double>((sim.cycles() - start_cycle) / clock_hz)));
    }
    vbuddy.lights(0);
    return 0;
}

int run_pdf(const std::string& data) {
    constexpr std::size_t MAX_BUILD_CYCLES = 10'000'000;

    // a0 holds a bin value once `LBU a0, base_pdf(a1)`, the first instruction of _loop3, has
    // written back. The CPU is pipelined, so follow instructions through the Memory stage
    // (where only instructions on the real path arrive) rather than watching the fetch PC.
    const std::uint32_t display_pc = Program::symbol_address("pdf", "display");
    const std::uint32_t lbu_pc = Program::symbol_address("pdf", "_loop3");

    CpuSim sim({.program = Program::program_path("pdf"), .data = data});
    reset(sim);
    const auto mem_stage_pc = [&] { return CpuView(sim.get()).mem_stage_pc(); };

    // Run init + build at full speed; nothing is plotted until display is reached.
    while (mem_stage_pc() != display_pc) {
        sim.tick();
        if (sim.cycles() > MAX_BUILD_CYCLES)
            throw std::runtime_error("pdf: display never reached after " +
                                     std::to_string(MAX_BUILD_CYCLES) + " cycles");
    }
    std::cout << "pdf: built in " << sim.cycles() << " cycles, plotting\n";

    Vbuddy vbuddy;
    vbuddy.header("PDF: " + std::filesystem::path(data).stem().string());
    std::uint32_t in_writeback = 0;  // PC of the instruction in Write Back
    while (!vbuddy.stop_requested()) {
        const auto entering_writeback = mem_stage_pc();
        sim.tick();
        if (in_writeback == lbu_pc) {  // the LBU just wrote a0
            vbuddy.plot(static_cast<int>(sim->a0), 0, 255);
            vbuddy.cycle(static_cast<int>(sim.cycles()));
        }
        in_writeback = entering_writeback;
    }
    return 0;
}

int usage() {
    std::cerr << "usage: vbuddy_cpu f1 [clock_hz]\n"
                 "       vbuddy_cpu pdf <data.mem>\n";
    return 2;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc < 2) return usage();
    const std::string mode = argv[1];

    try {
        if (mode == "f1") return run_f1(argc > 2 ? std::stod(argv[2]) : 830.0);
        if (mode == "pdf" && argc > 2) return run_pdf(argv[2]);
    } catch (const std::exception& e) {
        std::cerr << "vbuddy_cpu: " << e.what() << '\n';
        return 1;
    }
    return usage();
}
