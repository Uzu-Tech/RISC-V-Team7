# Personal statement: Kobi Uzu ([Uzu-Tech](https://github.com/Uzu-Tech))

I own the repository. My two main contributions were the *testing and verification framework*
(including benchmarking) and the *branch prediction extension*. I also wrote the register file
and ALU, and integrated the single-cycle and pipelined CPUs (summarised at the end).

Commit links go to GitHub. The branch prediction work is on the branch-prediction branch.

## 1. Testing and verification

My aim was to make testing a CPU as quick as testing ordinary software. A test should be a few
lines, it should run with one command, and when it fails it should say why without opening a
waveform. I built the framework as a few small C++ layers, each usable on its own:

| Layer | What it does | Commits |
|---|---|---|
| [simulator.hpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/include/simulator.hpp) | Clocks any module compiled by Verilator, with an optional waveform. Shared by unit tests, CPU tests, the Vbuddy runner and the benchmarks. | [480a197](https://github.com/Uzu-Tech/RISC-V-Team7/commit/480a197), [9174885](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9174885) |
| [program.hpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/include/program.hpp) | Loads a C or assembly program by name, or builds one from inline assembly in the test. Labels are looked up from the disassembly, so tests can say "run until done". | [480a197](https://github.com/Uzu-Tech/RISC-V-Team7/commit/480a197), [9174885](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9174885) |
| [cpu.hpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/include/cpu.hpp) | Reads the CPU's internal state: registers, PC, the retiring instruction, performance counters. CpuRunner follows instructions as they retire, so the same test works on the single-cycle and the pipelined CPU. | [480a197](https://github.com/Uzu-Tech/RISC-V-Team7/commit/480a197), [9174885](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9174885), [ce06684](https://github.com/Uzu-Tech/RISC-V-Team7/commit/ce06684) |
| [cpu_testbench.hpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/verification/tests/top/cpu_testbench.hpp) | Test helpers for GoogleTest: load_cpu, run_to_label, EXPECT_REG("a0", 42). | [480a197](https://github.com/Uzu-Tech/RISC-V-Team7/commit/480a197), [2d7d652](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2d7d652) |

- *Writing a test* takes a short program and a few register checks, for example
  [pipeline.cpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/verification/tests/top/pipeline.cpp).
- *Debugging:* a failing check prints every register and the last retired PC. Every test also
  writes its own waveform, named after the test.

*Build system: one command to build, and options for everything else.* I wrote the
[CMakeLists.txt](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/CMakeLists.txt) and
[Makefile](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/Makefile)
([6d9ac3d](https://github.com/Uzu-Tech/RISC-V-Team7/commit/6d9ac3d),
[480a197](https://github.com/Uzu-Tech/RISC-V-Team7/commit/480a197),
[9174885](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9174885); Pranav contributed the macOS fix)
so that nobody had to remember toolchain or Verilator commands:
- *Robust.* A fresh clone builds with make deps and make, on Linux, macOS or Windows (through WSL).
- *No setup for new work.* A new C or assembly file is compiled automatically, and a new folder
  under verification/tests/ becomes a testbench, with its name choosing the RTL module.
- *Options.* One module's tests (TEST=), the F1 clock rate (F1_HZ=), the pdf data set
  (DIST=) and the branch predictor (BP=) can all be chosen on the command line.
- *Working with the given tb/ flow.* make verify runs the given doit.sh unchanged, and
  fails if a test failed, which doit.sh itself doesn't do. The RTL builds both ways: top.sv
  includes types.sv for doit.sh, and the CMake build can load any program at run time.

*Benchmarking: measuring whether an idea helps.* A passing test only shows that the CPU is
correct, not that it's fast. So I added hardware performance counters
([perf_counter.sv](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/perf_counter.sv))
and a benchmark runner (make bench). It reports cycles per instruction (CPI), load-use stalls, branch accuracy and the
CPI lost to stalls and flushes for each program
([ce06684](https://github.com/Uzu-Tech/RISC-V-Team7/commit/ce06684)). Each benchmark's result is
also checked, so a broken run isn't reported as real numbers. The pipeline tests use the same
counters: they check that a stall or flush happens exactly when it should, not just that the
results are right ([727b045](https://github.com/Uzu-Tech/RISC-V-Team7/commit/727b045)).

*Vbuddy: running the CPU on real hardware.* The given Vbuddy library is a set of C functions
with no checks. I wrapped it in a small C++ Vbuddy class
([vbuddy.hpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/vbuddy/vbuddy.hpp);
[d36dee2](https://github.com/Uzu-Tech/RISC-V-Team7/commit/d36dee2),
[35dbf0a](https://github.com/Uzu-Tech/RISC-V-Team7/commit/35dbf0a)) that gives a clear error when the
device isn't set up, only sends values that change so the slow USB link doesn't hold back the
simulation, and closes the device cleanly on Ctrl+C. The runner
([vbuddy_cpu.cpp](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/vbuddy/vbuddy_cpu.cpp))
uses the same simulator, program and CPU helpers as the tests, so the CPU on the Vbuddy is the
one the tests checked, with any branch predictor.
- *make f1* shows a0 on the lights and the display, and the Vbuddy's button starts the sequence. Ivan
  made it run at a real clock rate (F1_HZ, 830 Hz by default, to match the delays in f1.S) and
  print the time and cycles between each light change, which shows the delays are right
  ([09f0151](https://github.com/Uzu-Tech/RISC-V-Team7/commit/09f0151)).
- *make pdf DIST=...* runs at full speed until the program reaches display, then plots one
  point each time the display loop loads a value of the distribution. Because the CPU is pipelined, the load is fetched
  several cycles before it writes a0, so the runner plots when the load retires, not when its
  PC is fetched.

## 2. Branch prediction extension

### Building the comparison framework first
Before writing any predictor, I made predictors easy to swap and compare
([992b4f8](https://github.com/Uzu-Tech/RISC-V-Team7/commit/992b4f8)):
- *Choosing a predictor.*
  [branch_predictor.sv](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/branch_predictor.sv)
  wraps every predictor behind the same ports, chosen by name, for example
  make test BP=gshare. Fetch predicts the next PC, and Execute checks the prediction, redirects
  Fetch if it was wrong, and sends the outcome back to train the predictor.
- *Comparing predictors.* make bench-bp builds the CPU once per predictor and writes
  [bp_results.md](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/bench/bp_results.md),
  with tables of branch accuracy, mispredicts per 1000 instructions and CPI lost to flushes.
- *Benchmarks that measure prediction itself.* bubble_sort (data-dependent branches),
  box_blur (nested loops and an edge check that usually goes one way), branch_patterns (biased, alternating,
  repeating and dependent branches) and fibonacci (calls and returns). The F1 and pdf programs
  are only checked: their loops are very easy to predict and were dominating the averages.

To make the extension possible I also restructured the pipeline. Each stage's outputs are now one
packed struct, held in a single parameterised
[pipe_reg](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/pipe_reg.sv) with a
valid bit. This replaced four separate pipeline register modules, so carrying a prediction from
Fetch to Execute only meant adding a field in types.sv.

### Improving the predictor step by step
Average branch accuracy over the four benchmarks. All columns include the return address stack.

| Step | Predictor | Accuracy | What it fixed |
|---|---|--:|---|
| 0 | Not taken (baseline) | 51.3% | — |
| 1 | [BTFN](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/bp_btfn.sv) (backward taken, forward not taken): a backward jump is a loop, so predict taken | 73.0% | Loops: bubble_sort 25.5% → 74.6% |
| 2 | [Bimodal](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/bp_bimodal.sv): a 2-bit counter per branch remembers which way it usually goes | 81.1% | Learns each branch's bias: branch_patterns 41.7% → 65.4% |
| 3 | [gshare](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/bp_gshare.sv) (global history, shared table): counters chosen by the PC XOR the last 8 branch outcomes | *90.5%* | Learns patterns: branch_patterns 65.4% → 93.5% |

The CPI lost to mispredicts fell from 0.153 to 0.027. gshare is slightly worse than bimodal on box_blur (87.4% against
89.3%): mixing in the history spreads each branch over several counters, and each one has to learn
the branch separately. gshare passes the counter it used along the pipeline with the
instruction, so Execute trains that same counter even though the history has changed by then.

### Return address stack
After gshare, most of fibonacci's mispredicts were ret instructions. A return is a JALR (jump to an
address in a register), so a predictor that only guesses taken or not taken can't know where it
goes.
[branch_decoder.sv](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/branch_decoder.sv)
spots calls and returns in Fetch from the register they use: the RISC-V specification reserves
ra and t0 for return addresses.
[stack.sv](https://github.com/Uzu-Tech/RISC-V-Team7/blob/branch-prediction/rtl/stack.sv) pushes
the return address on a call and predicts it on a return. This raised fibonacci's accuracy from
57.4% to 85.9%, even with the not-taken baseline. The stack only pushes or pops when Fetch moves on, so a stall
can't repeat a push or pop.

## 3. Other contributions
- *Register file and ALU* ([504b5af](https://github.com/Uzu-Tech/RISC-V-Team7/commit/504b5af)).
  *Shared types package and instruction_t struct*
  ([7248281](https://github.com/Uzu-Tech/RISC-V-Team7/commit/7248281),
  [d310be0](https://github.com/Uzu-Tech/RISC-V-Team7/commit/d310be0)).
- *Single-cycle integration.* Refactored the team's modules so they fit together into the
  single-cycle CPU ([17a50ef](https://github.com/Uzu-Tech/RISC-V-Team7/commit/17a50ef)).
- *Pipelined CPU.* Wrote the hazard unit for load-use stalls and branch flushes
  ([4aaf0be](https://github.com/Uzu-Tech/RISC-V-Team7/commit/4aaf0be)). Merged the pipelined top
  (pipeline registers and forwarding by Ankit and Pranav) into the pipelined CPU
  ([8323ccd](https://github.com/Uzu-Tech/RISC-V-Team7/commit/8323ccd)).

## What I learned and mistakes

### Testing and tools
- *Benchmarks can measure the wrong thing.* My first branch benchmarks used * and %. Our CPU has no
  multiply or divide instructions, so these compile to calls to GCC's helper library (libgcc).
  Its loops made up most of the branches, so the results were about libgcc rather than my
  program's branches. I only spotted it because the
  branch count was far higher than the program's loops could explain. I learned to check that a
  measurement measures what I intend before trusting it.
- *Too many tests.* I wrote detailed unit tests for the forwarding and hazard units. They added a
  lot of code that would have to be rewritten whenever the RTL changed. I removed them
  ([992b4f8](https://github.com/Uzu-Tech/RISC-V-Team7/commit/992b4f8)): the pipeline tests already
  check stalls, flushes and forwarding through the whole CPU. More tests isn't always better: tests
  should check behaviour that matters, not how a module happens to be built.
- *Committing too much at once.* All the branch prediction work went into one commit of 42 files
  ([992b4f8](https://github.com/Uzu-Tech/RISC-V-Team7/commit/992b4f8)), which is hard to review
  and hard to undo in part.

### Branch prediction
- *Restructuring in one big step.* I changed every pipeline stage to the new structs and
  pipe_reg at once. Most modules stopped compiling, and with so much changed at the same time,
  each bug was hard to trace to its cause.
- *Measure first.* Each predictor was chosen by what the previous one still got wrong, and the
  return address stack only came about because the results pointed at ret.
- *Keep it simple.* Restoring the return stack after a mispredict added complexity but made no
  difference to any benchmark, so I kept the simpler design.

## What I would do differently
One process would avoid all four mistakes: *small, measured steps.*
1. *Plan the step and how to check it.* Before changing the RTL, decide what the change should
   do and which test or benchmark will show it. For a benchmark, check its branch count and where
   the branches come from before trusting its results.
2. *Change one thing.* For example, move one pipeline stage to the new struct, not all of them.
3. *Check it.* Run the whole-CPU tests and the benchmarks. With only one change, a failure points
   straight at its cause. Only add a unit test where a module has behaviour the CPU tests can't
   reach, so the tests don't break every time the design changes.
4. *Commit it.* One commit per working step, with a message saying what changed and why: for
   example one per pipeline stage, and one per predictor.

## Use of AI
I used AI as an assistant, not as a replacement for doing the work myself.

- *Learning new concepts.* It was a quick way to understand an idea before implementing it, such
  as how branch predictors like gshare work.
- *Learning SystemVerilog patterns.* It showed me patterns such as named packed structs, which
  made the pipeline much more readable.
- *Boilerplate.* It wrote repetitive code, such as parts of the test setup, which saved a lot of
  time.
- *Build systems.* It was very useful for CMake and Make, where small details are easy to get
  wrong and hard to debug, so I could spend more time on the CPU itself.
- *Reviewing my drafts.* I usually wrote the first version of the code myself, then asked AI for
  improvements. I kept the suggestions that helped and dropped the ones that didn't.
- *Report tables.* It turned benchmark results into the tables in the reports.
- *Searching the git history.* It found my commits so this statement could link to them.

I made sure I understood every line, whether I or AI wrote it, and I made all the system-level
design decisions.