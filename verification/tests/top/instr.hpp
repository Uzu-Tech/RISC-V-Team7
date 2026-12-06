#include <ostream>
#include <string>
#include <vector>

#include "gtest/gtest.h"
#include "cpu_testbench.hpp"

struct InstrCase {
    std::string name;
    std::vector<Register> init;
    std::string run;
    std::vector<Register> expected;
};

inline void PrintTo(const InstrCase& instr_case, std::ostream* os) { *os << instr_case.name; }

class InstrTest : public CpuTestbench,
                  public ::testing::WithParamInterface<InstrCase> {
protected:
    void run_case() {
        const InstrCase& c = GetParam();

        std::string initial_asm{};
        for (const auto& [reg_name, value] : c.init) {
            initial_asm += "li " + reg_name + ", " + hex32(static_cast<std::uint32_t>(value)) + "\n";
        }

        load_cpu("instr_" + c.name, initial_asm + c.run);
        run_until_halt();
        EXPECT_REGS(c.expected);
    }
};

inline std::string case_name(const ::testing::TestParamInfo<InstrCase>& info) {
    return info.param.name;
}