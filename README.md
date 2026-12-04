# RISC-V-Team7

## Stock-return benchmark on the single-cycle CPU

Two R-type instructions share the `custom-0` opcode (`0x0b`) and require `funct7=0`.
`GPROD2` (`funct3=0`) reads two signed byte vectors. `MATVEC2` (`funct3=1`)
reads a row-major 2×2 signed byte matrix and a two-component signed byte vector.
Components are packed from the least significant byte upward. Both instructions
write two signed 16-bit lanes to one register, with the first result in the low lane.

Each day supplies one vector of SP and FTSE returns. For consecutive vectors
`a=(ax,ay)` and `b=(bx,by)`, the low lane holds `ax*bx + ay*by` and the high lane
holds `ax*by - ay*bx`. The equivalent matrix has rows `[ax, ay]` and `[-ay, ax]`.
The workbook contains 536 observations from 5 January 2009 to 22 February 2011.
Scaling by 1000 and rounding ties to even produced 535 adjacent pairs with
zero components clipped to the agreed range of −127 to 127.
[UCI dataset, O. Akbilgic, CC BY 4.0](https://doi.org/10.24432/C54P4J)

### CPU results

All 535 stored output words matched the independent integer reference on every run.
For the first pair, both instructions produced `0xFF9F000C` (dot 12, wedge −97).

| Implementation | Prepacked compute cycles/pair | Prepacked loop cycles | Daily-stream loop cycles | Daily cycles/pair | Speedup vs scalar, daily stream |
|---|---:|---:|---:|---:|---:|
| Scalar RV32I | 117.26 | 65,946 | 65,946 | 123.26 | 1.00× |
| GPROD2 | 1 | 3,745 | 3,745 | 7 | 17.61× |
| MATVEC2 | 1 | 3,745 | 7,490 | 14 | 8.80× |

Every prepacked pair occupies two words. Python supplies the matrix in the
MATVEC2 run. The daily-stream runs all use the same 536 packed vectors in RAM,
one word per day. MATVEC2 constructs its matrix with seven extra RV32I instructions
per pair. That accounts for the entire 3,745-cycle gap between the custom instructions.
The scalar baseline uses four signed shift-and-add software multiplications per pair.
Its cycle count depends on the input values and this implementation.

The harness counts simulated rising clock edges from the first input load
through the last loop branch. The six shared instructions per pair are two loads,
one output store, two pointer updates and one branch. The compute column measures
the interval between the loads and the store. Each instruction retires in one
cycle on this core, so each loop-cycle total also gives its retired-instruction
count. Workbook I/O, quantization, RAM preloading, startup, and the halt loop are
outside the interval. The stress test also checks 81 signed boundary cases and
100,000 seeded random pairs against the reference on both custom instructions.

### Standalone synthesis

| Unit | Generic combinational cells | Registers | Longest mapped path (logic levels) |
|---|---:|---:|---:|
| GPROD2 | 2,002 | 0 | 39 |
| MATVEC2 | 1,836 | 0 | 36 |

Yosys 0.9 and Berkeley ABC mapped both standalone units to the same generic gate
set. MATVEC2 used 8.3% fewer cells in this flow. Physical area, power and clock
frequency require a target technology and timing constraints.

### Reproduce

With the build dependencies below, run these commands from the repository root.
The benchmark target prints the measured instruction counts, cycle counts and
mismatches for all six runs.

```sh
python3 data/prepare.py
make benchmark
make test
```

The [assembly loops](testbench/asm/stock_features.S) and
[CPU benchmark](testbench/tests/top/stock_features.cpp) define the measurement.
The following commands reproduce the standalone synthesis with Yosys and Berkeley ABC on the path.

```sh
for unit in gprod2 matvec2; do
    yosys -p "read_verilog -sv rtl/$unit.sv; synth -top $unit -noabc; abc -exe berkeley-abc -g simple; stat; ltp"
done
```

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
