# RISC-V RV32I Processor: Team 7

| Member | Commits as | Personal statement |
|---|---|---|
| Kobi Uzu | `Uzu-Tech`, `Kobi Uzu` | [statements/kobi_uzu.md](statements/kobi_uzu.md) |
| Ankit Gupta | `Ankit Gupta`, `ankit` | [statements/ankit_gupta.md](statements/ankit_gupta.md) |
| Pranav Sharma | `Pranav-Sharma1`, `Pranav Sharma` | [statements/Pranav-Personal-Contribution README.md](statements/Pranav-Personal-Contribution%20README.md) |
| Ivan Morago | `1moragoivan1-hue`, `Ivan M`, `IvanionTech` | [Ivan’s personal statement](statements/IVAN_CONTRIBUTIONS.md) |

Each statement is its member's own work. Kobi committed some statements on behalf of their authors.

## What we achieved

We built a pipelined RV32I processor with hazard handling and a set-associative data cache. It is
fully verified, and it has several extensions. All of it is on `main`. Some branches give more
detail than `main`, especially the extension branches. Each of these keeps its own tests,
programs and evaluation: see [Where to find our work](#where-to-find-our-work).

- **Single-cycle RV32I CPU** (branch `single-cycle-CPU`). Passes the given tests.
- **5-stage pipelined CPU** with forwarding, load-use stalls and branch flushes. Passes the given
  tests, our F1 program and the reference pdf program.
- **The full RV32I base instruction set,** except `FENCE`, `ECALL` and `EBREAK`, **and the full M
  extension** (multiply, divide and remainder). A divide takes 33 cycles and holds the pipeline
  until it finishes.
- **Data cache:** a write-back hierarchy with 4 KiB L1, 16 KiB L2 and 64 KiB L3 by default.
  Each level uses two ways per set and LRU replacement.
- **Branch prediction:** you choose the predictor at build time from not-taken,
  backward-taken/forward-not-taken, bimodal and gshare. Every predictor has a return address stack.
- **Exception handling:** an illegal instruction is skipped and its cause is recorded in `mcause`,
  which `csrr rd, mcause` reads.
- **Post-quantum encryption support:** custom instructions for modular multiplication (`modmulq`)
  and Keccak speed up the ML-KEM-512 key exchange that establishes a shared key for encryption.
- **Geometric algebra and matrix extension:** `gprod2` (2D geometric product) and `matvec2`
  (2×2 matrix times vector).

[`rtl/README.md`](rtl/README.md) describes every module, gives the extension encodings and says who
wrote each module.

## Where to find our work

`main` holds the final CPU with every extension. The branches below hold each earlier version of
the CPU. They also hold each extension as its author built it, with more tests, programs and
evaluation than `main` has. Our other branches were only used to merge work into `main`.

| Branch | What it holds |
|---|---|
| `single-cycle-CPU` | The single-cycle CPU, with unit tests for the ALU, branch unit, control unit and data memory. |
| `pipelined-cpu` | The first pipelined CPU, before the pipeline was restructured, with unit tests for the forwarding and hazard units. |
| `pipeline_cache` | The data cache, with Ankit's cache benchmarks. |
| `branch-prediction` | Branch prediction and the restructured pipeline: stage structs and one generic pipeline register. `main` was built from it, and its README explains each predictor. |

**Extensions**

| Branch | What it holds |
|---|---|
| `exception-handling` | Exception handling and its tests. It also has a signed overflow exception, which `main` leaves out because RV32I arithmetic wraps on overflow. |
| [post-quantum-extension](https://github.com/Uzu-Tech/RISC-V-Team7/tree/post-quantum-extension) | Ivan’s hardware for speeding up post-quantum key exchange on the pipelined CPU. It includes Keccak and modular multiplication hardware, the C program for a complete key exchange, standalone and pipeline tests, and cycle counts for each stage of acceleration. |
| [vector-products](https://github.com/Uzu-Tech/RISC-V-Team7/tree/vector-products) | The single-cycle CPU integration of `gprod2` and `matvec2`. Run `make benchmark` on that branch to compare their cycle counts for the same dot and wedge products. |

`gprod2` and `matvec2` use the custom-0 opcode on `vector-products` and custom-2 on `main`, where
`modmulq` uses custom-0.

## Building and running

From the cloned or unzipped repository, open a terminal in the directory containing the
top-level `Makefile`. The simulator runs on your computer using Verilator 5 and a native C++20
compiler. The tests use GoogleTest. RISC-V GCC compiles the programs that run inside the
simulated CPU.

```sh
make deps                  # install dependencies with apt-get or Homebrew
verilator --version        # check that the version starts with 5.
```

On Ubuntu 22.04, the default packages include Verilator 4 and a RISC-V assembler that cannot
read `.option arch, +m` in the multiply/divide test. On that release, install Verilator 5.x
and a bare-metal RISC-V toolchain with RV32I/ILP32 support (tested with GCC 12.2 and
binutils 2.39). Put their `bin` directories first on your `PATH` before the first build.
[Verilator installation guide](https://verilator.org/guide/latest/install.html#git-quick-install) ·
[RISC-V GNU toolchain installation guide](https://github.com/riscv-collab/riscv-gnu-toolchain#installation)

Build the simulator and run the tests from the repository root. This uses CMake 3.20 or newer.

```sh
make
```

The tests run without a Vbuddy attached. A successful run ends with `100% tests passed`.

### If CMake cannot find Threads

Configuring with the bare-metal RISC-V C++ compiler produced this error on Ubuntu.

```text
CMake Error at /usr/share/cmake-3.22/Modules/FindPackageHandleStandardArgs.cmake:230 (message):
  Could NOT find Threads (missing: Threads_FOUND)
```

CMake checks for the simulator's thread support using the C++ compiler cached in the build
directory. If it selected `riscv64-unknown-elf-g++` or `riscv64-elf-g++`, use the host
compiler in a fresh build directory. From the repository root, run

```sh
CXX=/usr/bin/c++ make BUILD=build/host
```

Use `BUILD=build/host` on subsequent Make commands to reuse that configuration.

### Other commands

```sh
make verify                # run the given tests with the given tb/doit.sh
make f1                    # run our F1 program on the Vbuddy (F1_HZ= sets the clock rate)
make pdf DIST=gaussian     # run the reference pdf program on the Vbuddy (gaussian, noisy or triangle)
make bench                 # benchmark the CPU: CPI, stalls and branch accuracy
make bench-bp              # compare the branch predictors
make bench-opt             # CPI after each optimisation, on slow memory
```

`BP=<predictor>` chooses the branch predictor for any command: `not_taken` (the default), `btfn`,
`bimodal` or `gshare`. `make verify` always uses `not_taken`, because `tb/doit.sh` builds the CPU
itself. `CPU_PARAMS="-G<param>=<value> ..."` sets other `top.sv` parameters, such as the cache
options. For the Vbuddy commands, copy `vbuddy.cfg.example` to `vbuddy.cfg` and put your serial port
on its first line.

Connect the Vbuddy and run `make f1`. With the default predictor, each regular light change
takes 1,632 simulated cycles. The default clock is 1,632 Hz, so one more light comes on about
every second. The terminal prints the elapsed milliseconds and CPU cycles for each change,
including the final hold before all the lights go out. Press Ctrl+C to stop.

## Verification

| Test | Result |
|---|---|
| Given tests (`tb/asm`, `make verify`) | 5 of 5 pass on `main`, `single-cycle-CPU` and `pipelined-cpu`: [`tb/results/given_tests.log`](tb/results/given_tests.log) |
| Our tests (`verification/tests/top`, `make`) | 13 of 13 pass: [`tb/results/our_tests.log`](tb/results/our_tests.log) |
| F1 program on the Vbuddy | [Watch the F1 starting lights](tb/results/vbuddy-f1-lights.mp4) |
| Reference pdf program on the Vbuddy | [Watch the Vbuddy plot the distribution](tb/results/vbuddy-pdf.mp4) |

Our tests run whole programs on the CPU:
- **Integration tests:** stores and loads, branches, jumps and recursion. They check the registers
  after each program.
- **M extension:** every multiply and divide, including dividing by zero and signed overflow.
  Divides also run back to back, next to loads, and during a cache miss.
- **F1:** the lights come on in order, each one the same number of cycles after the last, then go
  off.
- **pdf:** for each of the three distributions, every bin the display loop shows matches the same
  count done in C++.

## Performance

`make bench-opt` adds each optimisation in turn on slow memory, where an L1 lookup takes 4 cycles
and main memory takes 200 cycles per word. The table gives the average cycles per instruction (CPI)
over four benchmark programs:

| | No cache, not-taken | + L1 cache, write-through | + write-back | + gshare predictor |
|---|--:|--:|--:|--:|
| Average CPI | 97.07 | 28.67 | 4.31 | 4.18 |
| Speedup | 1.0x | 3.4x | 22.5x | 23.2x |

Branch predictors on the same four programs, with 1-cycle memory:

| | `not_taken` | `btfn` | `bimodal` | `gshare` |
|---|--:|--:|--:|--:|
| Branch accuracy | 51.3% | 73.0% | 81.1% | **90.5%** |
| CPI lost to mispredicts | 0.153 | 0.099 | 0.067 | **0.027** |

The full tables are in [`bench/opt_results.md`](bench/opt_results.md),
[`bench/bp_results.md`](bench/bp_results.md) and [`bench/results.md`](bench/results.md).

## Team contributions

**Principal** means that member did most of the work on that part. **Helped** means they
contributed some of it. [`rtl/README.md`](rtl/README.md) gives the same for each module.

| Part | Kobi | Ankit | Pranav | Ivan |
|---|:-:|:-:|:-:|:-:|
| F1 assembly (`tb/f1/f1.S`) and Vbuddy demonstration | | | | Principal |
| ALU | Principal | | | |
| Register file | Principal | Helped | | |
| Control unit, sign extension | Helped | | Principal | |
| Full RV32I instruction set | | | Principal | |
| Instruction memory | | Helped | Principal | |
| Data memory, load/store unit | | Principal | | |
| Program counter | | | | Principal |
| Single-cycle CPU integration | Principal (module interfaces) | | | Principal (complete `top.sv` wiring) |
| Pipeline registers and stage split | Helped | Principal | | |
| Forwarding unit | Helped | Principal | Principal | |
| Hazard unit | Principal | | | |
| Pipeline restructure (stage structs, `pipe_reg`) | Principal | | | |
| Data cache | | Principal | | |
| Branch prediction | Principal | | | |
| Exception handling | | | Principal | |
| Post-quantum encryption support, M extension | | | | Principal |
| Geometric algebra extension (`gprod2`, `bca_accumulator`) | | | Principal | |
| Matrix extension (`matvec2`) | | | | Principal |
| Vector-product benchmarking (`gprod2` and `matvec2`) | | | Helped | Principal |
| Merging the extensions into `main` | Principal | | | |
| Test framework, CMake and Make | Principal | Helped | Helped | Helped |
| Integration test programs | Helped | | | Principal |
| F1 and pdf tests | Principal | | | |
| Vbuddy runner | Principal | | | Helped |
| Benchmarks | Principal | Helped | | |

## AI usage declaration

Each member declares their own use of AI below. Our personal statements give more detail.

**Kobi:** I used an AI coding assistant for:
- learning new concepts, such as how branch predictors work, and SystemVerilog patterns;
- boilerplate in the test framework, and the CMake and Make build;
- reviewing my own drafts;
- porting the extension branches onto the restructured pipeline in `main`;
- drafting documentation and benchmark tables.

I reviewed and understood everything it produced, and I made the design decisions myself.

**Pranav:** I used generative AI for:
- getting a working CMake setup on macOS, when my CMake files kept failing;
- researching the geometric product formulation;
- brainstorming tests for my SystemVerilog.

I verified its output, and I implemented the extension in code myself.

**Ankit:** I used an AI coding assistant for the following tasks.

- Learning how cache replacement, write policies and store forwarding work.
- Breaking my design into smaller steps and drafting checklists of what each part needed to do, which I added as comments in the code.
- Helping write and debug parts of the cache RTL, tests and benchmark code.
- Formatting my SystemVerilog and C++ code to make it easier to read.
- Reviewing documentation drafts and formatting benchmark results.

I made the system design decisions and decided what to change at each iteration. I reviewed the suggested code and made sure I understood what every line did.

**Ivan**

- AI helped me understand PQClean’s C code.
- AI wrote the PQC linker script, startup assembly and CMake code for the ML-KEM builds.
- I used AI to brainstorm the Keccak layout and plan coverage before writing my top-module tests.
- I led the vector-product benchmark with help from Pranav. I compared `GPROD2` and `MATVEC2` with
  prepacked operands and with two packed vectors to measure the cost of building the matrix.
  I used AI to help write the assembly loops in `vector_products.S` and the C++ test harness in
  `vector_products.cpp`, which checks the results and counts simulated cycles.
- AI helped me format my statement and check it covered what the brief asked for.

## Repository layout

```text
rtl/            the CPU (top.sv is the top module), with rtl/README.md
tb/             the given tests (asm/, tests/, doit.sh) and reference program, our F1 program (f1/)
                and the test results (results/)
verification/   our tests (tests/top/) and their programs
bench/          the benchmark runner, its programs and results
include/        C++ simulation helpers shared by the tests, benchmarks and Vbuddy runner
vbuddy/         the Vbuddy library and runner (make f1, make pdf)
statements/     personal statements
TeamProject.md  the project brief
```
