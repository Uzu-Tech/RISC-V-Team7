# RISC-V Team 7: Single-Cycle RV32I CPU

This branch holds our first CPU, the single-cycle version. It implements the full RV32I base set, apart from FENCE, ECALL/EBREAK and CSR. The project overview, pipelined and cache branches, personal statements and AI usage declaration are on the [`main` branch](../../tree/main).

| Test | Result |
|---|---|
| Provided tests `tb/asm` (`make verify`) | All 5 tests pass ([full results](tb/test_out.log)) |
| Reference PDF program on Vbuddy (`make pdf`) | <!-- TODO: link to evidence --> |
| F1 starting lights on Vbuddy (`make f1`) | <!-- TODO: link to evidence --> |
| Our own tests (`make test`) | All 44 tests pass ([full results](verification/test_results.log)). |

## Quick start

Everything runs through `make`, which drives CMake. It works on Linux, macOS and Windows WSL.

```text
make deps                  one-off: install dependencies (apt-get or Homebrew)
make verify                provided tests (tb/doit.sh)
make test [TEST=top]       our tests, or a single module's
make check                 make test, then make verify
make f1 [F1_HZ=4000]       F1 starting lights on the Vbuddy (default 830 Hz)
make pdf [DIST=noisy]      reference PDF program on gaussian / noisy / triangle data
make clean                 delete build/ and the tb/doit.sh output
```

## Design

### Instruction set

| Group | Instructions | Format |
|---|---|---|
| Register–register ALU | `ADD SUB AND OR XOR SLL SRL SRA SLT SLTU` | R |
| Register–immediate ALU | `ADDI ANDI ORI XORI SLLI SRLI SRAI SLTI SLTIU` | I |
| Loads | `LB LH LW LBU LHU` | I |
| Stores | `SB SH SW` | S |
| Branches | `BEQ BNE BLT BGE BLTU BGEU` | B |
| Jumps | `JAL` / `JALR` | J / I |
| Upper immediate | `LUI AUIPC` | U |

### Microarchitecture

![Single-cycle Datapath](images/datapath.png)

As an example, `lbu x5, 3(x6)` passes through every block:

1. `instr_mem` fetches the instruction at `PC`, and `control_unit` decodes it as an I-type load.
2. `regfile` reads `x6`, and the ALU adds the sign-extended immediate to give the address.
3. `data_mem` reads the word at that address. `load_store` picks out the byte using `addr[1:0]` and zero-extends it.
4. The result mux writes that value to `x5`, and `PC` moves to `PC + 4`.

Branches take a different route at the end: `branch_unit` compares `rs1` and `rs2` and decides whether `PC` becomes `PC + imm`.

### Design decisions

- **Byte-addressed memories.** `load_store` handles access size, sign extension and byte enables, so `data_mem` stays simple.
- **Separate branch decision.** `control_unit` only signals that an instruction is a branch (`PC_BRANCH`). `branch_unit` decides whether it is taken, which keeps the comparison logic out of the decoder.
- **Shared types.** Enums and `instruction_t` live in `rtl/types.sv`, so every module decodes fields the same way.
- **Program loading.** The memories load `program.hex` / `data.hex` for `tb/doit.sh`, or `+PROGRAM=` / `+DATA=` in our own builds.

## Evidence

### Provided tests

<!-- TODO: gtest summary from tb/results/verify.log + link -->

### Reference program (PDF)

<!-- TODO: one Vbuddy screenshot per DIST (gaussian / noisy / triangle). Say whether pdf.s was modified, and that sine.mem is not in tb/reference. -->

### F1 starting lights

At the default `F1_HZ = 830`, the lights come on about one second apart, then stay on for a pseudo-random time of up to about five seconds. `a0[7:0]` drives the light bar and the 7-segment display.

<!-- TODO: video link (tb/f1/) + one line on how the random delay is generated -->

### Our own tests

<!-- TODO: one or two lines on module-level vs CPU-level coverage. Link tb/results/unit_tests.log. -->
Full details are in [`verification/README.md`](verification/README.md).

## Repository layout

```text
rtl/            the CPU (top.sv is the top module). Authorship is in rtl/README.md
tb/             provided tests, reference program, F1 program, evidence and results
verification/   our own tests
include/        C++ simulation helpers shared by the tests and the Vbuddy runner
vbuddy/         Vbuddy driver and vbuddy_cpu.cpp
```

## Team

<!-- TODO: names + one-line role each, linking to personal statements on main -->

## Dependencies

You need CMake ≥ 3.20, Verilator 5, GoogleTest and a RISC-V GCC toolchain. Either `riscv64-unknown-elf-*` or `riscv64-elf-*` works, but `tb/doit.sh` needs the `-unknown-elf` name.

- If the build cache picks up the cross-compiler, use a fresh build directory: `CXX=g++ make BUILD=build/native-tests`.
- If your package manager only has Verilator 4, install Verilator 5 and set `VERILATOR_ROOT`, or pass `-DVERILATOR_BIN=...` when you first run CMake.