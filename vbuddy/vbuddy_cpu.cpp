// Runs the CPU (rtl/top.sv) on the Vbuddy, using the same helpers as the testbenches (include/).
//
//   vbuddy_cpu f1 [clock_hz]
//       F1 starting lights (tb/f1/f1.S): a0[7:0] drives the neopixel bar and 7-segment display.
//       The simulation is paced to clock_hz (default 2000) so the light timing is visible.
//       The Vbuddy flag (rotary button) drives the CPU's trigger input.
//
//   vbuddy_cpu pdf <data.mem>
//       Reference pdf program (tb/reference/pdf.s) with <data.mem> loaded at 0x10000.
//       Once build has finished, each bin value the display loop loads into a0 is plotted.
//
// Run from the folder containing vbuddy.cfg. Ctrl+C stops the simulation cleanly.

#include <chrono>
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
    constexpr int BATCH = 50;  // cycles between pacing / display updates
    const auto poll_period = std::chrono::milliseconds(100);

    CpuSim sim({.program = Program::program_path("f1")});
    reset(sim);
    Vbuddy vbuddy(Vbuddy::SwitchMode::TOGGLE);
    vbuddy.header("F1 Lights");

    const auto start = clock::now();
    auto next_poll = start;
    while (!vbuddy.stop_requested()) {
        for (int i = 0; i < BATCH; ++i) sim.tick();

        vbuddy.lights(sim->a0 & 0xFF);
        vbuddy.hex(sim->a0 & 0xFF, 2);

        const auto now = clock::now();
        if (now >= next_poll) {  // USB round trips: only a few times a second
            sim->trigger = vbuddy.flag();
            vbuddy.cycle(static_cast<int>(sim.cycles()));
            next_poll = now + poll_period;
        }

        // Keep the simulated clock at clock_hz in real time.
        std::this_thread::sleep_until(start + std::chrono::duration_cast<clock::duration>(
            std::chrono::duration<double>(sim.cycles() / clock_hz)));
    }
    return 0;
}

int run_pdf(const std::string& data) {
    constexpr std::size_t MAX_BUILD_CYCLES = 10'000'000;

    // a0 holds a bin value right after `LBU a0, base_pdf(a1)`, the first instruction of _loop3.
    const std::uint32_t display_pc = Program::symbol_address("pdf", "display");
    const std::uint32_t plot_pc = Program::symbol_address("pdf", "_loop3") + 4;

    CpuSim sim({.program = Program::program_path("pdf"), .data = data});
    reset(sim);
    const auto pc = [&] { return CpuView(sim.get()).pc(); };

    // Run init + build at full speed; nothing is plotted until display is reached.
    while (pc() != display_pc) {
        sim.tick();
        if (sim.cycles() > MAX_BUILD_CYCLES)
            throw std::runtime_error("pdf: display never reached after " +
                                     std::to_string(MAX_BUILD_CYCLES) + " cycles");
    }
    std::cout << "pdf: built in " << sim.cycles() << " cycles, plotting\n";

    Vbuddy vbuddy;
    vbuddy.header("PDF: " + std::filesystem::path(data).stem().string());
    while (!vbuddy.stop_requested()) {
        sim.tick();
        if (pc() == plot_pc) {
            vbuddy.plot(static_cast<int>(sim->a0), 0, 255);
            vbuddy.cycle(static_cast<int>(sim.cycles()));
        }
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
        if (mode == "f1") return run_f1(argc > 2 ? std::stod(argv[2]) : 2000.0);
        if (mode == "pdf" && argc > 2) return run_pdf(argv[2]);
    } catch (const std::exception& e) {
        std::cerr << "vbuddy_cpu: " << e.what() << '\n';
        return 1;
    }
    return usage();
}
