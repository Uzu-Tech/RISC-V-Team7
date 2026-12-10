#pragma once
#include <cstdint>
#include <string>
#include <array>

class Vbuddy {
public:
    enum class SwitchMode : uint8_t {
        TOGGLE, ONE_SHOT
    };

    Vbuddy(SwitchMode switch_mode = SwitchMode::TOGGLE, std::uint8_t init_lights = 0);
    ~Vbuddy();

    // Only one Vbuddy so can't be copied
    Vbuddy(const Vbuddy&) = delete; 
    Vbuddy& operator=(const Vbuddy&) = delete;

    void header(const std::string& text);
    void clear();
    void plot(int y, int min, int max);
    void cycle(int n); // cycle count, bottom right

    // Outputs (only sent when the value changes)
    void lights(std::uint8_t pattern);                 // neopixel bar, one bit per light
    void hex(std::uint32_t value, int digits = 4);     // 7-segment display, low `digits` nibbles

    // Inputs (each is a USB round trip: don't call every simulation cycle)
    bool flag();                  
    void set_switch_mode(SwitchMode switch_mode); 
    int rotary();               

    // Stopwatch on the Vbuddy itself (real time, independent of the simulation)
    void start_watch();     // reset the stopwatch to 0
    int elapsed_ms();       // milliseconds since start_watch(); a USB round trip

    // True once Ctrl+C has been pressed. Check it in the simulation loop and exit it:
    //   while (!vbuddy.stop_requested()) { ... }
    bool stop_requested() const;

private:
    std::array<int, 6> shown_digits_;  // digit 1 (right) .. 5 (left); -1 = unknown
    int shown_lights_ = -1; // unknown until the first LED command
};
