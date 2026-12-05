# RISC-V-Team7

## F1 lights on Vbuddy

From the repository root, copy the serial-port config on the first run.
Set the port in `vbuddy.cfg` if your board uses a device other than `/dev/ttyUSB0`.

```sh
cp vbuddy.cfg.example vbuddy.cfg
make f1
```

`make f1` assembles `testbench/asm/f1.S` and loads it into the simulated CPU.
`testbench/f1.cpp` displays the low eight bits of register `a0` on the LED bar.
The terminal logs elapsed milliseconds and simulated CPU cycles between LED
changes. Each line shows the LED mask in `a0`, the pseudo-random state in `s1`,
and the loop count in `t5`. The `All-on hold` line measures the time from the
eighth light coming on to all eight turning off.
The Lab 3 circuit uses separate delays for the regular steps and the final hold.
The assembly uses about one second per light and about 40 ms per pseudo-random
count for the final hold, which can reach about five seconds on this setup.
Press Ctrl+C to stop.

## Build

Everything runs through `make`, which drives CMake. It works on Linux, macOS
and Windows WSL.

```sh
make deps      # one-off: install dependencies with apt-get or Homebrew
make           # compile the program, build and run every testbench
```

Other commands:

```text
make test                                   build and run every testbench
make test TEST=top                          build and run one module's testbench
make compile                                compile the program only
make compile PROGRAM=testbench/c/return_5.c compile a different .c or .S program
make clean                                  delete the build directory
```

`PROGRAM` defaults to `testbench/asm/program.S` and is remembered until you
pass a different one. `BUILD=path` changes the build directory (default
`build/`).

Dependencies: CMake ≥ 3.20, Verilator 5, GoogleTest, and a RISC-V GCC
toolchain (`riscv64-unknown-elf-*` on Debian/Ubuntu, `riscv64-elf-*` on
Homebrew — either is detected).

Build the testbenches with a native C++ compiler. CMake finds the RISC-V
cross-compiler separately for the firmware. If the build cache points at the
cross-compiler, configure a fresh build directory:

```sh
CXX=g++ make BUILD=build/native-tests
```

If your package manager supplies Verilator 4, install Verilator 5 and set
`VERILATOR_ROOT` to the directory containing its `verilator-config.cmake`
before running CMake. For an extracted package, pass
`-DVERILATOR_BIN=/path/to/verilator_bin` on the initial CMake configure if
the binary is outside the default search paths.

### Outputs

- `rtl/program.hex` — instruction memory image loaded by `instr_mem` with `$readmemh`
- `testbench/<program>.dis` — disassembly of the compiled program
- `build/compile_commands.json` — compile database for clangd

### Tests

Each `testbench/tests/<module>_tb.cpp` is verilated with `<module>` as the top
module and built as the target `<module>_test`. Every GoogleTest case is
registered with CTest as `<module>.<Suite>.<Test>`, so you can also filter
directly, e.g. `ctest --test-dir build -R top.`.

### Testing a program on the CPU

Every `testbench/asm/*.S` and `testbench/c/*.c` file is compiled to
`build/programs/<name>.hex`. `instr_mem` loads the file named by the
`+PROGRAM=<file>` plusarg (falling back to `rtl/program.hex`), so one test
binary can run any program:

```cpp
TEST_F(CpuTestbench, AddiNegativeImmediate) {
    auto& sim = load("addi_basic");   // testbench/asm/addi_basic.S
    sim.run(10, [](std::size_t) {});
    EXPECT_EQ(sim->a0, 3u);
}
```

To add one: drop a new `.S`/`.c` file in `testbench/asm` or `testbench/c`
(names must be unique across both), add a `TEST_F` in
`testbench/tests/top_tb.cpp`, and run `make test TEST=top`.
