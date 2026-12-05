#include <array>
#include <stdexcept>
#include <string_view>

namespace RISCV {
// Index = register number (x0..x31), value = ABI name
inline constexpr std::array<std::string_view, 32> ABI_NAMES = {
    "zero", "ra", "sp",  "gp",  "tp", "t0", "t1", "t2",
    "s0",   "s1", "a0",  "a1",  "a2", "a3", "a4", "a5",
    "a6",   "a7", "s2",  "s3",  "s4", "s5", "s6", "s7",
    "s8",   "s9", "s10", "s11", "t3", "t4", "t5", "t6",
};

// "a0" -> 10, "x5" -> 5, "fp" -> 8
constexpr unsigned reg_index(std::string_view name) {
    if (name == "fp") return 8;                       // alias for s0

    for (unsigned i = 0; i < ABI_NAMES.size(); ++i)
        if (ABI_NAMES[i] == name) return i;

    if (name.size() >= 2 && name[0] == 'x') {         // x0..x31
        unsigned n = 0;
        for (char c : name.substr(1)) {
            if (c < '0' || c > '9') throw std::invalid_argument("invalid register name");
            n = n * 10 + (c - '0');
        }
        if (n < 32) return n;
    }
    throw std::invalid_argument("invalid register name");
}
} 