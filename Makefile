# Build the RISC-V processor model, run its testbenches and run programs on the Vbuddy.
#
# Our tests (verification/, via CMake + GoogleTest)
#   make                                     compile the programs, build and run all our tests
#   make test TEST=top                       build and run one module's testbench
#   (programs are compiled to build/programs/ automatically by anything that needs them)
#
# Lecturers' verification tests (tb/, via their tb/doit.sh script)
#   make verify                              run every test in tb/tests (tb/asm/1_addi_bne.s .. 5_pdf.s)
#   make verify VERIFY_TESTS=tb/tests/verify.cpp   run specific testbench files
#   make check                               make test + make verify
#
# Benchmarks (bench/, separate from the tests)
#   make bench                               run every benchmark, print CPI, stalls, branch accuracy, ...
#                                            and save them to bench/results.md
#   make pqc                                run both ML-KEM benchmark series
#   make pqc-rv32im / make pqc-rv32i           run one benchmark series
#   make pqc-test                           run the standalone extension tests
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

# Lecturers' flow
VERIFY_TESTS ?=

# Benchmarks
BENCH_RESULTS ?= bench/results.md

# Vbuddy programs
F1_HZ      ?= 830
DIST       ?= gaussian
DIST_FILE   = tb/reference/$(DIST).mem

MAKEFLAGS += --no-print-directory

.PHONY: all configure test verify check bench pqc pqc-rv32im pqc-rv32i pqc-test vbuddy f1 pdf vbuddy-cfg deps clean

all: test

configure:
	cmake -S . -B "$(BUILD)"

test: configure
	+cmake --build "$(BUILD)" --target $(if $(TEST),$(TEST)_test,tests)
	ctest --test-dir "$(BUILD)" --output-on-failure $(if $(TEST),-R '^$(TEST)\.')

# Runs the lecturers' script exactly as they will: it verilates rtl/top.sv with
# tb/tests/verify.cpp and leaves waveforms, hex and disassembly in tb/test_out/<test>/.
# doit.sh always exits 0, so the gtest summary is checked to make failures fail make.
verify:
	@cd tb && ./doit.sh $(abspath $(VERIFY_TESTS)) 2>&1 | tee test_out.log
	@if grep -q '^\[  FAILED  \]' tb/test_out.log || ! grep -q '^\[  PASSED  \]' tb/test_out.log; then \
		echo "verify: FAILED (see tb/test_out.log)" >&2; exit 1; \
	else echo "verify: all lecturer tests passed"; fi

check: test verify

bench: configure
	+cmake --build "$(BUILD)" --target bench_cpu
	"$(BUILD)/bench_cpu" "$(BENCH_RESULTS)"

pqc: pqc-rv32im pqc-rv32i

pqc-rv32im pqc-rv32i: pqc-%:
	cmake -S . -B "$(BUILD)/$@" -DRISCV_BENCH_ARCH=$*
	+cmake --build "$(BUILD)/$@" --target bench_cpu
	"$(BUILD)/$@/bench_cpu" "$(BUILD)/$@/results.md"

pqc-test:
	cmake -S . -B "$(BUILD)/pqc-rv32im" -DRISCV_BENCH_ARCH=rv32im
	+cmake --build "$(BUILD)/pqc-rv32im" --target multiply_test divide_test modq_test keccak_test
	ctest --test-dir "$(BUILD)/pqc-rv32im" --output-on-failure \
	    -R '^(multiply|divide|modq|keccak)\.'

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
	sudo apt-get install -y cmake build-essential verilator libgtest-dev \
		gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
else ifneq ($(shell command -v brew),)
	brew install cmake verilator googletest riscv64-elf-gcc riscv64-elf-binutils
else
	@echo "Install CMake, Verilator 5, GoogleTest and a RISC-V GCC toolchain manually." >&2
	@exit 1
endif

clean:
	rm -rf "$(BUILD)" tb/test_out tb/test_out.log tb/program.hex tb/data.hex
