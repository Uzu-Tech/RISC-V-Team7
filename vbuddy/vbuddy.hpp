#pragma once

// A small wrapper around the course's vbuddy.cpp.
//
// - Opens the connection in the constructor and closes it in the destructor (RAII),
//   and puts the terminal back how it found it (vbdGetkey changes it).
// - Only sends the light bar and 7-segment digits when they change: every call
//   is a USB round trip, so this keeps simulations fast.
// - vbuddy.cpp is included in exactly one file (vbuddy_device.cpp), so its globals,
//   macros and `using namespace std` never leak into our code.
//
// Usage:
//     Vbuddy vbd;                 // port from ./vbuddy.cfg; throws if it can't connect
//     vbd.header("F1 Lights");
//     vbd.lights(0b0000'0111);    // neopixel bar
//     vbd.hex(0xBFC0);            // 7-segment display
//     if (vbd.flag()) ...         // rotary encoder button
//     vbd.start_watch(); ... vbd.elapsed_ms();   // stopwatch on the Vbuddy

#include <array>
#include <cstdint>
#include <string>

class Vbuddy {
public:
    // Connects using the port in ./vbuddy.cfg; throws std::runtime_error if it can't.
    Vbuddy();
    ~Vbuddy();

    Vbuddy(const Vbuddy&) = delete;
    Vbuddy& operator=(const Vbuddy&) = delete;

    // TFT screen
    void header(const std::string& text);
    void clear();
    void plot(int y, int min, int max);  // next point on the scrolling plot
    void cycle(int n);                   // cycle count, bottom right

    // Outputs (only sent when the value changes)
    void lights(std::uint8_t pattern);                 // neopixel bar, one bit per light
    void hex(std::uint32_t value, int digits = 4);     // 7-segment display, low `digits` nibbles

    // Inputs (each is a USB round trip: don't call every simulation cycle)
    bool flag();                  // rotary encoder button
    void one_shot(bool enabled);  // true: flag clears after it is read; false: toggles
    int rotary();                 // rotary encoder value

    // Stopwatch on the Vbuddy itself (real time, independent of the simulation)
    void start_watch();     // reset the stopwatch to 0
    int elapsed_ms();       // milliseconds since start_watch(); a USB round trip

    // Keyboard: the key pressed in the terminal, or 0. Doesn't use the Vbuddy.
    char key();

private:
    std::array<int, 6> shown_digits_;  // digit 1 (right) .. 5 (left); -1 = unknown
    int shown_lights_ = -1;
};