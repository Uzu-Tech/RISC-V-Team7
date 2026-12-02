#include <format>
#include <ostream>
#include <string>
#include <vector>

#include "gtest/gtest.h"
#include "cpu.hpp"

struct InstrCase {
    std::string name;
    std::vector<Register> init;
    std::string run;
    std::vector<Register> expected;
};

inline std::string hex32(std::int64_t v) {
    return std::format("0x{:08X}", static_cast<std::uint32_t>(v));
}

inline void PrintTo(const InstrCase& instr_case, std::ostream* os) { *os << instr_case.name; }

class InstrTest : public CpuTestbench,
                  public ::testing::WithParamInterface<InstrCase> {
protected:
    void run_case() {
        const InstrCase& c = GetParam();

        std::string inital_asm{};
        for (const auto& [reg_name, value] : c.init) {
            inital_asm += std::format("li {}, {}\n", reg_name, hex32(value)); 
        }

        load_cpu("instr_" + c.name, inital_asm + c.run);
        run_until_halt();
        EXPECT_REGS(c.expected);
    }
};

inline std::string case_name(const ::testing::TestParamInfo<InstrCase>& info) {
    return info.param.name;
}