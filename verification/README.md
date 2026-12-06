# verification: Our Own Tests

These tests go beyond the provided ones in `tb/`. Each RTL module gets a
GoogleTest testbench, and the whole CPU is tested with assembly and C programs.
Run them all with `make test` from the repo root, or one module with
`make test TEST=<module>`.

<!-- TODO: A short summary of the testing approach and what it caught, for the assessor:
     unit tests per module, randomised tests with a reference model (alu, control_unit,
     branch_unit, sign_extend), and CPU-level programs checked at labels and at halt.
     Mention the bugs these tests found, which is good individual evidence. -->

## What is tested

| Testbench | What it checks | Author(s) |
|---|---|---|
| `tests/alu/` | <!-- TODO --> | <!-- TODO --> |
| `tests/branch_unit/` | Taken / not taken for every branch type, signed vs unsigned edges, pass-through of other PC sources | <!-- TODO --> |
| `tests/control_unit/` | Control signals for every instruction type; unknown opcodes keep safe defaults | <!-- TODO --> |
| `tests/data_mem/` | Byte-enabled writes, misaligned reads, clock edge, memory bounds | <!-- TODO --> |
| `tests/instr_mem/` | Reads instructions at the base address and after it | <!-- TODO --> |
| `tests/load_store/` | Load sign/zero extension and store byte masks for each size | <!-- TODO --> |
| `tests/sign_extend/` | <!-- TODO --> | <!-- TODO --> |
| `tests/top/` | Whole CPU: single instructions, branches, F1 light sequence, C programs with nested calls and the stack | <!-- TODO --> |

## Layout

```text
asm/, c/             test programs, compiled to build/programs/<name>/
runtime/             start-up (sets sp, calls main) and halt code linked into those programs
tests/<module>/      GoogleTest testbench for each RTL module
tests/waves.hpp      current_test_trace_path(): per-test waveform path for any testbench
```

The shared C++ helpers live in `include/` at the repo root, so the Vbuddy runner
can use them too:

```text
simulator.hpp        clocked Verilator simulation with optional FST waveform
cpu.hpp              CpuSim, reset(), CpuView (PC, registers, instruction memory)
program.hpp          find, build and look up labels in compiled programs
riscv.hpp            register names
```

Nothing in `include/` depends on GoogleTest. The test-only parts, such as the
`CpuTestbench` fixture and the `EXPECT_REG` macros, live in
`tests/top/cpu_testbench.hpp`.

## How the testbenches are built

Each folder `tests/<module>/` is verilated with `<module>` as the top module
and built as the target `<module>_test`. Every GoogleTest case is registered
with CTest as `<module>.<Suite>.<Test>`, so you can also filter directly, e.g.
`ctest --test-dir build -R top.`. Waveforms are written to
`build/waves/<module>/`.

Each RTL module is verilated once, into the library `<module>_model`. The
`top_test` testbench and `vbuddy_cpu` both link the same `top_model`.

## Testing a program on the CPU

These sources are compiled to `build/programs/<name>/<name>.{elf,hex,dis}`:

- every `asm/*.S` and `c/*.c` file
- `tb/f1/f1.S` and `tb/reference/pdf.s`

In CMake builds, `instr_mem` loads the file given by the `+PROGRAM=<file>`
plusarg, so one test binary can run any program:

```cpp
TEST_F(CpuTestbench, NestedCallsReturnTheArraySum) {
    load_cpu("nested_calls_array");   // verification/c/nested_calls_array.c
    run_until_halt();
    EXPECT_REG("a0", 20);
}
```

`CpuTestbench` also provides `run_to_label("<label>")` to stop at a label in the
program, and `label_pc("<label>")` to get its address.

To add one, drop a new `.S`/`.c` file in `asm/` or `c/`, add a `TEST_F` under
`tests/top/`, and run `make test TEST=top`. Program names must be unique across
all of these folders.

Outside of tests, the same helpers drive the CPU directly:

```cpp
CpuSim sim({.program = Program::program_path("pdf"), .data = "tb/reference/gaussian.mem"});
reset(sim);
while (CpuView(sim.get()).pc() != Program::symbol_address("pdf", "display")) sim.tick();
```

`+PROGRAM=` and `+DATA=` only work in CMake builds, which define
`USE_PLUSARGS`. `tb/doit.sh` builds without it because Verilator aborts on
`$value$plusargs` when the C++ testbench never calls `commandArgs()`.

## Adding a module testbench

Create `tests/<module>/<module>.cpp`. CMake picks it up automatically and
verilates `<module>` as the top. For a waveform per test, create the simulator
with:

```cpp
#include "simulator.hpp"
#include "waves.hpp"

TestBench::Simulator<Vdut> sim{{.trace_path = current_test_trace_path()}};
```
