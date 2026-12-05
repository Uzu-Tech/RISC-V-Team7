#include "vbuddy.hpp"

#include <csignal>
#include <fstream>
#include <stdexcept>
#include <string>

#include "vbuddy.cpp"

namespace {

volatile std::sig_atomic_t stop_flag = 0;

void on_interrupt(int) {
    stop_flag = 1;
    std::signal(SIGINT, SIG_DFL);  // a second Ctrl+C kills the program if the loop never checks
}

void check_cfg() {
    std::ifstream cfg("vbuddy.cfg");
    if (!cfg)
        throw std::runtime_error("cannot find vbuddy.cfg in the current folder: "
                                 "copy vbuddy.cfg.example and set your serial port");

    std::string line;
    if (!std::getline(cfg, line) || line.empty())
        throw std::runtime_error("vbuddy.cfg is empty: put your serial port on the first line");
    if (cfg.eof())  // getline reached the end of the file, so the line had no newline after it
        throw std::runtime_error("vbuddy.cfg needs a newline after the port name");
}

}  // namespace

Vbuddy::Vbuddy(SwitchMode mode, std::uint8_t init_lights) : shown_lights_(init_lights) {
    shown_digits_.fill(-1); // -1 means empty digit

    check_cfg();
    if (vbdOpen() != 1)
        throw std::runtime_error("cannot open the Vbuddy: check the USB cable, "
                                 "the port in vbuddy.cfg, and permissions");

    set_switch_mode(mode);
    lights(shown_lights_);

    // Ctrl+C asks the simulation loop to stop instead of killing the program,
    // so the loop can exit normally and this object's destructor closes the Vbuddy.
    stop_flag = 0;
    std::signal(SIGINT, on_interrupt);
}

Vbuddy::~Vbuddy() {
    std::signal(SIGINT, SIG_DFL);
    vbdClose();
}

void Vbuddy::header(const std::string& text) { vbdHeader(text.c_str()); }

void Vbuddy::clear() { vbdClear(); }

void Vbuddy::plot(int y, int min, int max) { vbdPlot(y, min, max); }

void Vbuddy::cycle(int n) { vbdCycle(n); }

void Vbuddy::lights(std::uint8_t pattern) {
    if (shown_lights_ == pattern) return;
    vbdBar(pattern);  
    shown_lights_ = pattern;
}

void Vbuddy::hex(std::uint32_t value, int digits) {
    for (int digit = 1; digit <= digits && digit <= 5; ++digit) {
        const int nibble = (value >> (4 * (digit - 1))) & 0xF;
        if (shown_digits_[digit] != nibble) {
            vbdHex(digit, nibble);
            shown_digits_[digit] = nibble;
        }
    }
}

bool Vbuddy::flag() { return vbdFlag(); }

void Vbuddy::set_switch_mode(SwitchMode switch_mode) { 
    vbdSetMode(switch_mode == SwitchMode::ONE_SHOT); 
}

int Vbuddy::rotary() { return vbdValue(); }

void Vbuddy::start_watch() { vbdInitWatch(); }

int Vbuddy::elapsed_ms() { return vbdElapsed(); }

bool Vbuddy::stop_requested() const { return stop_flag != 0; }