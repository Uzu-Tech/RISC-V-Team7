# RISC-V-Team7

## Quick start

Everything runs through `make`, which drives CMake. It works on Linux, macOS
and Windows WSL.

```sh
make deps      # one-off: install dependencies with apt-get or Homebrew
make verify    # run the provided verification tests (tb/asm) with tb/doit.sh
make f1        # run our F1 starting-lights program on the Vbuddy
make pdf       # run the reference PDF program on the Vbuddy
make check     # run our own tests and the provided verification tests
```

## Commands

```text
Provided verification tests (tb/)
  make verify                                run tb/doit.sh: every test in tb/tests/verify.cpp
  make verify VERIFY_TESTS=tb/tests/verify.cpp   run specific testbench files

Programs on the Vbuddy
  make f1                                    F1 starting lights (tb/f1/f1.S)
  make f1 F1_HZ=4000                         ... with a faster simulated clock (default 830 Hz)
  make pdf                                   reference program tb/reference/pdf.s on gaussian data
  make pdf DIST=noisy                        ... on tb/reference/<DIST>.mem (gaussian, noisy, triangle)

Our tests (verification/)
  make  /  make test                         build and run every testbench
  make test TEST=top                         build and run one module's testbench

Other
  make check                                 make test, then make verify
  make clean                                 delete build/ and the tb/doit.sh output
```

`BUILD=path` changes the build directory (default `build/`).

## Compare cached and uncached pipelines

Run `make bench` to compare uncached RAM with one, two, or three levels of cache. The caches write dirty lines back on eviction.
Select a hierarchy with `ENABLE_DATA_CACHE=1`, `WRITE_BACK=1`, and `CACHE_LEVELS=1`, `2`, or `3`.
The three cache levels hold 4, 16, and 64 KiB. Each set has two ways. A line holds 16 bytes
and moves between caches in one cycle after lookup. RAM transfers each line as four words.
On a store miss, the cache fetches the line before updating it.

Each configuration runs bubble sort, both image sizes, the histogram, and the Gaussian
reference program with the same inputs. At the end of each run, the runner pauses the CPU
and requests a flush. The caches write their dirty lines down to RAM, starting with L1.
The reported total includes the flush. The runner compares the registers and RAM with the
uncached run and calculates the expected histogram counts separately.

To change benchmark timing, set the CMake cache variables before running the benchmark:

```sh
cmake -S . -B build -DBENCH_L1_CYCLES=4 -DBENCH_MEMORY_CYCLES=200
make bench
```


## Provided verification tests (`tb/`)

`make verify` runs the lecturers' `tb/doit.sh` script unchanged. It verilates
`rtl/top.sv` with `tb/tests/verify.cpp`, assembles each program in `tb/asm`,
and checks the value of `a0` after running it. The make target also fails if
any test fails, since `doit.sh` itself always exits successfully.

- Test log: `tb/test_out.log`
- Per-test waveform, hex and disassembly: `tb/test_out/<test>/`

The script relies on the following, which the RTL provides:

- `top` has the ports `clk`, `rst`, `trigger` and `a0`. `trigger` is unused
  because the F1 sequence starts automatically.
- `instr_mem` loads `program.hex`, and `data_mem` loads `data.hex` at
  `0x10000`, both from the working directory.
- The RTL is lint-clean under `verilator -Wall`. The script treats warnings as
  errors.

## Running on the Vbuddy

Copy `vbuddy.cfg.example` to `vbuddy.cfg` in the repo root and put your
Vbuddy's serial port (for example `/dev/ttyUSB0`) on the first line. Press
Ctrl+C to stop a run.

- **`make f1`** runs `tb/f1/f1.S`. Bits 7:0 of `a0` drive the light bar and
  the 7-segment display. The simulation is paced to `F1_HZ` cycles per second
  so the light timing can be seen. The Vbuddy flag button drives the CPU's
  `trigger` input.
  At 830 Hz, the lights come on about one second apart, with a pseudo-random
  all-on hold of up to about five seconds. The terminal logs the elapsed
  milliseconds and simulated CPU cycles for each change, the LED mask in
  `a0`, the random state in `s1`, and the delay loop count in `t5`.
- **`make pdf`** runs `tb/reference/pdf.s` with `tb/reference/<DIST>.mem`
  loaded at `0x10000`. The PDF is built at full speed. Each bin the display
  loop loads into `a0` is then plotted, as the reference document asks.

Both use `vbuddy/vbuddy_cpu.cpp`, which is built as `build/vbuddy_cpu`.

## Repository layout

```text
rtl/                 the CPU (top.sv is the top module)
tb/                  submission folder: provided tests (asm/, tests/, doit.sh), reference
                     program and data (reference/), and our F1 program (f1/f1.S)
verification/        our own tests
  asm/, c/           test programs, compiled to build/programs/<name>/
  runtime/           start-up and halt code linked into those programs
  tests/<module>/    GoogleTest testbench for each RTL module
include/             C++ simulation helpers shared by the tests and the Vbuddy runner
  simulator.hpp      clocked Verilator simulation with optional FST waveform
  cpu.hpp            CpuSim, reset(), CpuView (PC, registers, instruction memory)
  program.hpp        find, build and look up labels in compiled programs
  riscv.hpp          register names
vbuddy/              Vbuddy driver and vbuddy_cpu.cpp (make f1 / make pdf)
```

Nothing in `include/` depends on GoogleTest. The test-only parts, such as the
`CpuTestbench` fixture and the `EXPECT_REG` macros, live in
`verification/tests/top/cpu_testbench.hpp`.

## Our tests (`verification/`)

Each folder `verification/tests/<module>/` is verilated with `<module>` as the
top module and built as the target `<module>_test`. Every GoogleTest case is
registered with CTest as `<module>.<Suite>.<Test>`, so you can also filter
directly, e.g. `ctest --test-dir build -R top.`. Waveforms are written to
`build/waves/<module>/`.

Each RTL module is verilated once, into the library `<module>_model`. The
`top_test` testbench and `vbuddy_cpu` both link the same `top_model`.

### Testing a program on the CPU

These sources are compiled to `build/programs/<name>/<name>.{elf,hex,dis}`:

- every `verification/asm/*.S` and `verification/c/*.c` file
- `tb/f1/f1.S` and `tb/reference/pdf.s`

In CMake builds, `instr_mem` loads the file given by the `+PROGRAM=<file>`
plusarg, so one test binary can run any program:

```cpp
TEST_F(CpuTestbench, RecursiveFibonacci) {
    load_cpu("fibonacci");   // verification/c/fibonacci.c
    run_until_halt();
    EXPECT_REG("a0", 55);
}
```

To add one, drop a new `.S`/`.c` file in `verification/asm` or
`verification/c`, add a `TEST_F` under `verification/tests/top/`, and run
`make test TEST=top`. Program names must be unique across all of these
folders.

Outside of tests, the same helpers drive the CPU directly:

```cpp
CpuSim sim({.program = Program::program_path("pdf"), .data = "tb/reference/gaussian.mem"});
reset(sim);
while (CpuView(sim.get()).pc() != Program::symbol_address("pdf", "display")) sim.tick();
```

`+PROGRAM=` and `+DATA=` only work in CMake builds, which define
`USE_PLUSARGS`. `tb/doit.sh` builds without it because Verilator aborts on
`$value$plusargs` when the C++ testbench never calls `commandArgs()`.

## Dependencies

You need:

- CMake ≥ 3.20
- Verilator 5
- GoogleTest
- a RISC-V GCC toolchain: `riscv64-unknown-elf-*` on Debian/Ubuntu or
  `riscv64-elf-*` on Homebrew (either is detected)

`tb/doit.sh` uses `riscv64-unknown-elf-*` by name.

Build the testbenches with a native C++ compiler. CMake finds the RISC-V
cross-compiler separately for the programs. If the build cache points at the
cross-compiler, configure a fresh build directory:

```sh
CXX=g++ make BUILD=build/native-tests
```

If your package manager supplies Verilator 4, install Verilator 5 and set
`VERILATOR_ROOT` to the directory containing its `verilator-config.cmake`
before running CMake. For an extracted package, pass
`-DVERILATOR_BIN=/path/to/verilator_bin` on the initial CMake configure if
the binary is outside the default search paths.
