# Build the RISC-V processor model and run its testbenches.
#
#   make                                     compile the program, build and run all tests
#   make test TEST=top                       build and run one module's testbench
#   make compile                             compile every program in testbench/asm and testbench/c
#   make compile PROGRAM=testbench/c/return_5.c   also choose the default program (rtl/program.hex)
#   make deps                                install dependencies (apt-get or Homebrew)
#   make clean                               delete the build directory
#
# PROGRAM is remembered by CMake until you pass a different one.

BUILD   ?= build
TEST    ?=

MAKEFLAGS += --no-print-directory

.PHONY: all configure compile test benchmark deps clean

all: test

configure:
	cmake -S . -B "$(BUILD)"

compile: configure
	+cmake --build "$(BUILD)" --target programs

test: configure
	+cmake --build "$(BUILD)" --target $(if $(TEST),$(TEST)_test,tests)
	ctest --test-dir "$(BUILD)" --output-on-failure $(if $(TEST),-R '^$(TEST)\.')

benchmark: configure
	+cmake --build "$(BUILD)" --target top_test
	ctest --test-dir "$(BUILD)" --verbose -R '^top\.StockFeatures\.IstanbulReturns$$'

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
	rm -rf "$(BUILD)"
