#include <string>
#include "instr.hpp"


class AluImm : public InstrTest {};
TEST_P(AluImm, Executes) { run_case(); }

INSTANTIATE_TEST_SUITE_P(Addi, AluImm, ::testing::Values(
    InstrCase{.name="addi_positive",
              .init={{"t0", 0}},          .run="addi a0, t0, 5",     .expected={{"a0", 5}}},

    InstrCase{.name="addi_negative_result",
              .init={{"t0", 0}},          .run="addi a0, t0, -7",    .expected={{"a0", -7}}},

    InstrCase{.name="addi_negative_imm",
              .init={{"t0", 5}},          .run="addi a0, t0, -2",    .expected={{"a0", 3}}},

    InstrCase{.name="addi_max_imm",
              .init={{"t0", 0}},          .run="addi a0, t0, 2047",  .expected={{"a0", 2047}}},

    InstrCase{.name="addi_min_imm",
              .init={{"t0", 0}},          .run="addi a0, t0, -2048", .expected={{"a0", -2048}}},

    InstrCase{.name="addi_wraps_to_zero",
              .init={{"t0", -1}},         .run="addi a0, t0, 1",     .expected={{"a0", 0}}},

    InstrCase{.name="addi_signed_overflow",
              .init={{"t0", 0x7FFFFFFF}}, .run="addi a0, t0, 1",     .expected={{"a0", 0x80000000}}},

    InstrCase{.name = "addi_rd_equals_rs1", .run = R"S(
        li      a0, 1
        addi    a0, a0, 1
        addi    a0, a0, 1
    )S", .expected = {{"a0", 3}}},

    InstrCase{.name = "addi_write_to_x0_ignored", .run = R"S(
        addi    zero, zero, 7       # must have no effect
        addi    a0, zero, 1         # reads x0
    )S", .expected = {{"zero", 0}, {"a0", 1}}}
), case_name);