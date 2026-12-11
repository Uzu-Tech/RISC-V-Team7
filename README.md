# RISC-V-Team7 matrix extension

This branch adds two custom instructions to the single-cycle RV32I CPU.
`GPROD2` computes the geometric product of two 2D vectors. `MATVEC2` multiplies
a 2×2 matrix by a vector.

## Run the benchmark

```sh
make benchmark
```

Run this from the repository root with the [build dependencies](#build) installed.
It uses `build/vector-products` by default and prints simulated cycles and
output mismatches for both tests. Use `BUILD=path` to select another build directory.

| Inputs to the loop | `GPROD2` cycles/pair | `MATVEC2` cycles/pair |
|---|---:|---:|
| Each instruction gets prepacked operands | 7 | 7 |
| Both instructions start from two packed vectors | 7 | 14 |

Both instructions matched all eight hand-calculated cases in both tests. The
cases cover parallel and perpendicular vectors, swapped operands, zero, and
signed boundary values.

## Why the results differ

For vectors `a=(ax, ay)` and `b=(bx, by)`, `GPROD2` returns the dot product
`ax*bx + ay*by` and the wedge product `ax*by - ay*bx`. `MATVEC2` gives the same
two values when it multiplies the matrix with rows `[ax, ay]` and `[-ay, ax]`
by `b`. That gives the benchmark two ways to compute the same result. The
vectors use coordinates from −127 to 127 so `-ay` fits in a signed byte and
both results fit in signed 16-bit lanes.

With prepacked operands, both loops do the same work per pair. Two loads, a
custom instruction, a store, two pointer updates, and a branch take seven cycles
on this CPU. When each pair starts with two vectors, the matrix loop spends
seven more RV32I instructions packing its first operand. `GPROD2` uses half
the loop cycles in that case. If a matrix is already available or can be packed
once and reused, that per-pair packing cost goes away.

The test counts rising clock edges from the first input load through the final
loop branch. It checks every word stored to memory, and starts counting after
input setup and loop selection. [Assembly loops](testbench/asm/vector_products.S) · [C++ test](testbench/tests/top/vector_products.cpp)

## Instruction encoding

Both instructions are R-type with opcode `custom-0` (`0x0b`) and `funct7=0`.
Operands are packed from the least significant byte upward.

| Instruction | `funct3` | `rs1` | `rs2` | `rd` low / high 16 bits |
|---|---:|---|---|---|
| `GPROD2` | `0` | Signed byte vector | Signed byte vector | Dot / wedge |
| `MATVEC2` | `1` | Row-major signed byte matrix | Signed byte vector | First row result / second row result |

## Extension RTL contributions

| RTL | Contributors on this branch | Role |
|---|---|---|
| [`gprod2.sv`](rtl/gprod2.sv) | Pranav Sharma | Geometric product arithmetic |
| [`matvec2.sv`](rtl/matvec2.sv) | Ivan | Matrix–vector arithmetic |
| [`bca_accumulator.sv`](rtl/bca_accumulator.sv) | Pranav Sharma | Standalone wedge sum and pair counter |

Ivan added the custom instruction decode in [`control_unit.sv`](rtl/control_unit.sv),
the opcode and result selections in [`types.sv`](rtl/types.sv), and the wiring
for both instructions in [`top.sv`](rtl/top.sv). He also exposed
[`data_mem.sv`](rtl/data_mem.sv) to Verilator so the benchmark can preload its
operands. [Geometric product commit](https://github.com/Uzu-Tech/RISC-V-Team7/commit/ee67f988ace99e74bf4340edce6d22a93bb3af25) · [Matrix and CPU integration commit](https://github.com/Uzu-Tech/RISC-V-Team7/commit/437259a776e3ffc8d585aa3740cb06c7ee2a970e) · [Accumulator commit](https://github.com/Uzu-Tech/RISC-V-Team7/commit/ebed9fd45faa3b0418caff0b1091042f2fa15a65)

## Standalone synthesis

| Unit | Generic combinational cells | Registers | Longest mapped path (logic levels) |
|---|---:|---:|---:|
| GPROD2 | 2,002 | 0 | 39 |
| MATVEC2 | 1,836 | 0 | 36 |

Yosys 0.9 and Berkeley ABC mapped both standalone units to the same generic gate
set. MATVEC2 used 8.3% fewer cells in this flow. Physical area, power and clock
frequency require a target technology and timing constraints.

Run this command with Yosys and Berkeley ABC on the path to reproduce the
standalone synthesis. These are gate counts for the standalone units. The
benchmark above measures how many CPU cycles each assembly loop takes.

```sh
for unit in gprod2 matvec2; do
    yosys -p "read_verilog -sv rtl/$unit.sv; synth -top $unit -noabc; abc -exe berkeley-abc -g simple; stat; ltp"
done
```

## Build

The build needs CMake 3.20 or later, a native C++ compiler, Verilator 5,
GoogleTest, and a RISC-V GCC toolchain. CMake detects `riscv64-unknown-elf-*`
and `riscv64-elf-*` for compiling programs that run on the simulated CPU.

```sh
make deps            # Install dependencies with apt-get or Homebrew
make test            # Build and run all tests
make test TEST=top   # Run the CPU tests, including the benchmark cases
make compile         # Build the RISC-V test programs
```

The regular test build uses `build/`. If a CMake cache already points at a
cross-compiler, use a fresh directory for the native build.

```sh
CXX=g++ make test BUILD=build/native-tests
```

For Verilator 5 installed outside the normal search paths, configure the
benchmark build once with the paths to its CMake package and binary.

```sh
cmake -S . -B build/vector-products \
  -Dverilator_DIR=/path/to/share/verilator \
  -DVERILATOR_BIN=/path/to/bin/verilator_bin
make benchmark
```

### Testing a program on the CPU

CMake builds the assembly and C sources under `testbench/asm/` and `testbench/c/`.
Each program's ELF, hex image, and disassembly go in
`<build>/programs/<name>/`. The simulator passes the hex path to `instr_mem`
using `+PROGRAM=<file>`.

Add the program and a test in `testbench/tests/top/`, then run `make test TEST=top`.
`load_cpu` selects the program by its filename without the extension.

```cpp
TEST_F(CpuTestbench, ReturnsFive) {
    load_cpu("return_5");
    run_until_halt();
    EXPECT_REG("a0", 5);
}
```
