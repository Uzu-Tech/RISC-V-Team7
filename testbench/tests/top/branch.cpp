#include <cstdint>
#include <limits>
#include <string>
#include <string_view>
#include <vector>

#include "cpu.hpp"
#include "instr.hpp"

using Int32 = std::numeric_limits<std::int32_t>;  // min() = 0x80000000, max() = 0x7FFFFFFF

// Compares t0 with t1. a0 = 0 if the branch is taken (skipping `li a0, 1`), 1 if not.
std::string branch(std::string_view op) {
    return std::format("li a0, 0\n"
                       "{} t0, t1, end\n"
                       "li a0, 1\n"
                       "end:\n",
                       op);
}

const std::vector<Register> TAKEN     = {{"a0", 0}};
const std::vector<Register> NOT_TAKEN = {{"a0", 1}};

class Branch : public InstrTest {};
TEST_P(Branch, Executes) { run_case(); }

INSTANTIATE_TEST_SUITE_P(Bne, Branch, ::testing::Values(
    InstrCase{.name="bne_not_equal_taken",
              .init={{"t0", 5},  {"t1", 6}},            .run=branch("bne"),  .expected=TAKEN},

    InstrCase{.name="bne_equal",
              .init={{"t0", 5},  {"t1", 5}},            .run=branch("bne"),  .expected=NOT_TAKEN},

    InstrCase{.name="bne_equal_negative",
              .init={{"t0", -1}, {"t1", -1}},           .run=branch("bne"),  .expected=NOT_TAKEN},

    InstrCase{.name="bne_differ_in_sign_bit",
              .init={{"t0", Int32::min()}, {"t1", 0}},  .run=branch("bne"),  .expected=TAKEN}
), case_name);
