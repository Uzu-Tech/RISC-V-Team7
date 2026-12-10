# Build the RISC-V processor model, run its testbenches and run programs on the Vbuddy.
#
# Our tests (verification/, via CMake + GoogleTest)
#   make                                     compile the programs, build and run all our tests
#   make test TEST=top                       build and run one module's testbench
#   (programs are compiled to build/programs/ automatically by anything that needs them)
#
# Given verification tests (tb/, via the given tb/doit.sh script)
#   make verify                              run every test in tb/tests (tb/asm/1_addi_bne.s .. 5_pdf.s)
#   make verify VERIFY_TESTS=tb/tests/verify.cpp   run specific testbench files
#   make check                               make test + make verify
#
# Benchmarks (bench/, separate from the tests)
#   make bench                               run every benchmark, print CPI, stalls, branch accuracy, ...
#                                            and save them to bench/results.md
#   make bench-bp                            run every benchmark on every branch predictor and save a
#                                            side-by-side comparison to bench/bp_results.md
#   make bench-bp BPS="not_taken gshare"     ... only on these predictors
#   make bench-opt                           add each optimisation (cache, write-back, gshare) in turn
#                                            on slow memory and save the CPI table to bench/opt_results.md
#
# Branch predictor (rtl/branch_predictor.sv): add BP=<name> to test, bench, f1 or pdf, e.g.
#   make bench BP=not_taken                  (names: BP_KINDS in CMakeLists.txt; default not_taken)
#
# Programs on the Vbuddy (needs vbuddy.cfg in the repo root, see vbuddy.cfg.example)
#   make f1                                  F1 starting lights (tb/f1/f1.S)
#   make f1 F1_HZ=4000                       ... with a different simulated clock speed
#   make pdf                                 reference pdf program (tb/reference/pdf.s) on gaussian data
#   make pdf DIST=noisy                      ... on tb/reference/<DIST>.mem (gaussian, noisy, triangle)
#
# Other
#   make deps                                install dependencies (apt-get or Homebrew)
#   make clean                               delete the build directory and tb/ test output

BUILD   ?= build
TEST    ?=

# Given verification flow
VERIFY_TESTS ?=

# Branch predictor the CPU is built with, and the ones bench-bp compares (empty: all)
BP  ?= not_taken
BPS ?=

# Other top.sv parameters, e.g. CPU_PARAMS="-GL1_READ_CYCLES=4 -GMEMORY_READ_CYCLES=200"
CPU_PARAMS ?=

# Benchmarks
BENCH_RESULTS    ?= bench/results.md
BENCH_BP_RESULTS ?= bench/bp_results.md
BENCH_OPT_RESULTS ?= bench/opt_results.md

# Vbuddy programs
F1_HZ      ?= 1632
DIST       ?= gaussian
DIST_FILE   = tb/reference/$(DIST).mem

MAKEFLAGS += --no-print-directory

.PHONY: all configure test verify check bench bench-bp bench-opt vbuddy f1 pdf vbuddy-cfg deps clean

all: test

configure:
	cmake -S . -B "$(BUILD)" -DBP="$(BP)" -DBP_COMPARE="$(BPS)" -DCPU_PARAMS="$(CPU_PARAMS)"

test: configure
	+cmake --build "$(BUILD)" --target $(if $(TEST),$(TEST)_test,tests)
	ctest --test-dir "$(BUILD)" --output-on-failure $(if $(TEST),-R '^$(TEST)\.')

# Runs the given script unchanged: it verilates rtl/top.sv with
# tb/tests/verify.cpp and leaves waveforms, hex and disassembly in tb/test_out/<test>/.
# doit.sh always exits 0, so the gtest summary is checked to make failures fail make.
verify:
	@cd tb && ./doit.sh $(abspath $(VERIFY_TESTS)) 2>&1 | tee test_out.log
	@if grep -q '^\[  FAILED  \]' tb/test_out.log || ! grep -q '^\[  PASSED  \]' tb/test_out.log; then \
		echo "verify: FAILED (see tb/test_out.log)" >&2; exit 1; \
	else echo "verify: all given tests passed"; fi

check: test verify

bench: configure
	+cmake --build "$(BUILD)" --target bench_cpu
	"$(BUILD)/bench_cpu" "$(BENCH_RESULTS)"

bench-bp: configure
	+cmake --build "$(BUILD)" --target bench_bp
	"$(BUILD)/bench_bp" "$(BENCH_BP_RESULTS)"

bench-opt: configure
	+cmake --build "$(BUILD)" --target bench_opt
	"$(BUILD)/bench_opt" "$(BENCH_OPT_RESULTS)"

vbuddy: configure
	+cmake --build "$(BUILD)" --target vbuddy_cpu

vbuddy-cfg:
	@test -f vbuddy.cfg || { echo "No vbuddy.cfg in $(CURDIR): copy vbuddy.cfg.example to vbuddy.cfg" \
		"and put your Vbuddy's serial port (e.g. /dev/ttyUSB0) on the first line." >&2; exit 1; }

f1: vbuddy vbuddy-cfg
	"$(BUILD)/vbuddy_cpu" f1 $(F1_HZ)

pdf: vbuddy vbuddy-cfg
	@test -f "$(DIST_FILE)" || { echo "No $(DIST_FILE): choose DIST from" \
		"$(patsubst tb/reference/%.mem,%,$(wildcard tb/reference/*.mem))" >&2; exit 1; }
	"$(BUILD)/vbuddy_cpu" pdf "$(DIST_FILE)"

deps:
ifneq ($(shell command -v apt-get),)
	sudo apt-get update
	sudo apt-get install -y cmake build-essential verilator libgtest-dev zlib1g-dev liblz4-dev \
		gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
else ifneq ($(shell command -v brew),)
	brew install cmake verilator googletest lz4 riscv64-elf-gcc riscv64-elf-binutils
else
	@echo "Install CMake, Verilator 5, GoogleTest and a RISC-V GCC toolchain manually." >&2
	@exit 1
endif

clean:
	rm -rf "$(BUILD)" tb/test_out tb/test_out.log tb/program.hex tb/data.hex
