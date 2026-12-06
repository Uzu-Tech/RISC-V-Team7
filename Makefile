# Build the RISC-V processor model, run its testbenches and run programs on the Vbuddy.
#
# Our tests (verification/, via CMake + GoogleTest)
#   make                                     compile the programs, build and run all our tests
#   make test TEST=top                       build and run one module's testbench
#   make results                             run every test and save the results to verification/test_results.log
#   (programs are compiled to build/programs/ automatically by anything that needs them)
#
# Lecturers' verification tests (tb/, via their tb/doit.sh script)
#   make verify                              run every test in tb/tests (tb/asm/1_addi_bne.s .. 5_pdf.s)
#   make verify VERIFY_TESTS=tb/tests/verify.cpp   run specific testbench files
#   make check                               make test + make verify
#
# Programs on the Vbuddy (set your serial port in vbuddy/vbuddy.cfg)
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

# Vbuddy programs
F1_HZ      ?= 830
DIST       ?= gaussian
DIST_FILE   = tb/reference/$(DIST).mem
# Run from vbuddy/ because the Vbuddy driver reads vbuddy.cfg from the working directory.
VBUDDY_RUN  = cd vbuddy && "$(abspath $(BUILD))/vbuddy_cpu"

# Saved results of our tests (committed, linked from the README)
RESULTS_LOG = verification/test_results.log

MAKEFLAGS += --no-print-directory

.PHONY: all configure test results verify check vbuddy f1 pdf deps clean

all: test

configure:
	cmake -S . -B "$(BUILD)"

test: configure
	+cmake --build "$(BUILD)" --target $(if $(TEST),$(TEST)_test,tests)
	ctest --test-dir "$(BUILD)" --output-on-failure $(if $(TEST),-R '^$(TEST)\.')

# Runs every test in verification/ and saves the ctest summary (one line per test, plus the
# output of any failure) to $(RESULTS_LOG). The log is written even if tests fail, and starts
# with the commit tested, so commit your changes first.
results: configure
	+cmake --build "$(BUILD)" --target tests
	@{ echo "Commit: $$(git rev-parse --short HEAD)$$(git diff --quiet HEAD -- . ':!$(RESULTS_LOG)' || echo ' + uncommitted changes')"; \
	   echo "Date:   $$(date -u '+%Y-%m-%d %H:%M UTC')"; echo; \
	   ctest --test-dir "$(BUILD)" --output-on-failure 2>&1 | sed 's|$(CURDIR)/||g'; } > $(RESULTS_LOG)
	@tail -n 3 $(RESULTS_LOG)
	@grep -q '^100% tests passed' $(RESULTS_LOG) || { echo "results: some tests FAILED, see $(RESULTS_LOG)" >&2; exit 1; }
	@echo "results: saved to $(RESULTS_LOG)"

# Runs the lecturers' script exactly as they will: it verilates rtl/top.sv with
# tb/tests/verify.cpp and leaves waveforms, hex and disassembly in tb/test_out/<test>/.
# doit.sh always exits 0, so the gtest summary is checked to make failures fail make.
verify:
	@cd tb && ./doit.sh $(abspath $(VERIFY_TESTS)) 2>&1 | tee test_out.log
	@if grep -q '^\[  FAILED  \]' tb/test_out.log || ! grep -q '^\[  PASSED  \]' tb/test_out.log; then \
		echo "verify: FAILED (see tb/test_out.log)" >&2; exit 1; \
	else echo "verify: all lecturer tests passed"; fi

check: test verify

vbuddy: configure
	+cmake --build "$(BUILD)" --target vbuddy_cpu

f1: vbuddy
	$(VBUDDY_RUN) f1 $(F1_HZ)

pdf: vbuddy
	@test -f "$(DIST_FILE)" || { echo "No $(DIST_FILE): choose DIST from" \
		"$(patsubst tb/reference/%.mem,%,$(wildcard tb/reference/*.mem))" >&2; exit 1; }
	$(VBUDDY_RUN) pdf "$(abspath $(DIST_FILE))"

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
