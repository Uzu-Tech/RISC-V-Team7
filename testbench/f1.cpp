#include "Vtop.h"
#include "Vtop___024root.h"
#include "vbuddy.hpp"

#include <bit>
#include <bitset>
#include <chrono>
#include <cstdint>
#include <iostream>
#include <string>
#include <thread>

namespace {
using Clock = std::chrono::steady_clock;

// s1 holds the pseudo-random state that selects the final hold length.
constexpr unsigned s1_register = 9;
// a0 holds the LED pattern, with one light per bit in its low byte.
constexpr unsigned a0_register = 10;
// t5 holds the inner-loop count for the current delay, for a light step or the final hold.
constexpr unsigned t5_register = 30;
constexpr auto cycle_period = std::chrono::milliseconds(1);

void tick(Vtop& cpu) {
    cpu.clk = 0;
    cpu.eval();
    cpu.clk = 1;
    cpu.eval();
}
}

int main() {
    // The build assembles f1.S and supplies the path to f1.hex as F1_HEX.
    const std::string program_arg = std::string{"+PROGRAM="} + F1_HEX;
    const char* args[] = {"f1_vbuddy", program_arg.c_str()};
    VerilatedContext context;
    context.commandArgs(2, args);
    Vtop cpu(&context);

    Vbuddy board;
    board.header("F1 Lights");

    cpu.rst = 1;
    tick(cpu);
    cpu.rst = 0;

    const auto& registers = cpu.rootp->top__DOT__u_regfile__DOT__registers;
    std::cout << "F1 lights running. Press Ctrl+C to stop." << std::endl;
    std::uint8_t last_pattern = 0;
    auto last_change = Clock::now();
    std::uint64_t cycles_since_change = 0;

    while (!board.stop_requested() && !context.gotFinish()) {
        const auto next_tick = Clock::now() + cycle_period;
        tick(cpu);
        ++cycles_since_change;

        const auto light_pattern = static_cast<std::uint8_t>(registers[a0_register]);
        if (light_pattern != last_pattern) {
            board.lights(light_pattern);
            const auto now = Clock::now();
            const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(now - last_change);

            const std::string event = light_pattern == 0
                ? "All-on hold" : "Light " + std::to_string(std::popcount(light_pattern));
            std::cout << event << " | " << elapsed.count() << " ms"
                      << " | " << cycles_since_change << " CPU cycles"
                      << " | a0=" << std::bitset<8>(light_pattern)   // used to format output
                      << " s1=" << registers[s1_register]
                      << " t5=" << registers[t5_register] << std::endl;

            last_pattern = light_pattern;
            last_change = now;
            cycles_since_change = 0;
        }
        std::this_thread::sleep_until(next_tick);
    }

    board.lights(0);
    cpu.final();
}
