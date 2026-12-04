// The only file that includes the course's vbuddy.cpp (unchanged), so its globals,
// macros and `using namespace std` stay inside this file. Only the documented
// vbd...() functions are used, never its internals.

#include "vbuddy.hpp"

#include <fstream>
#include <stdexcept>
#include <string>

#include <termios.h>
#include <unistd.h>

#include "vbuddy.cpp"

namespace {

termios saved_terminal;
bool terminal_saved = false;

// vbdOpen() always reads ./vbuddy.cfg. It crashes if the file is missing and drops
// the last character of the port name if the line has no newline, so check first.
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

Vbuddy::Vbuddy() {
    shown_digits_.fill(-1);

    check_cfg();
    if (vbdOpen() != 1)
        throw std::runtime_error("cannot open the Vbuddy: check the USB cable, "
                                 "the port in vbuddy.cfg, and permissions");

    // vbdGetkey() changes the terminal's settings, so remember them to restore later.
    terminal_saved = tcgetattr(STDIN_FILENO, &saved_terminal) == 0;
}

Vbuddy::~Vbuddy() {
    vbdClose();
    if (terminal_saved) tcsetattr(STDIN_FILENO, TCSANOW, &saved_terminal);
}

void Vbuddy::header(const std::string& text) { vbdHeader(text.c_str()); }

void Vbuddy::clear() { vbdClear(); }

void Vbuddy::plot(int y, int min, int max) { vbdPlot(y, min, max); }

void Vbuddy::cycle(int n) { vbdCycle(n); }

void Vbuddy::lights(std::uint8_t pattern) {
    if (shown_lights_ == pattern) return;
    vbdBar(pattern);  // needs vbuddy.cpp 1.4 or later
    shown_lights_ = pattern;
}

void Vbuddy::hex(std::uint32_t value, int digits) {
    for (int digit = 1; digit <= digits && digit <= 5; ++digit) {
        const int nibble = static_cast<int>((value >> (4 * (digit - 1))) & 0xF);
        if (shown_digits_[digit] != nibble) {
            vbdHex(digit, nibble);
            shown_digits_[digit] = nibble;
        }
    }
}

bool Vbuddy::flag() { return vbdFlag(); }

void Vbuddy::one_shot(bool enabled) { vbdSetMode(enabled ? 1 : 0); }

int Vbuddy::rotary() { return vbdValue(); }

void Vbuddy::start_watch() { vbdInitWatch(); }

int Vbuddy::elapsed_ms() { return vbdElapsed(); }

char Vbuddy::key() { return vbdGetkey(); }