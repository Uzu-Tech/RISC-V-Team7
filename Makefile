# Build the RISC-V processor model and run its testbenches.
#
#   make                                     compile the program, build and run all tests
#   make test TEST=top                       build and run one module's testbench
#   make benchmark                           compare GPROD2 and MATVEC2
#   make compile                             compile every program in testbench/asm and testbench/c
#   make deps                                install dependencies (apt-get or Homebrew)
#   make clean                               delete the build directory
#
# Use a separate benchmark build unless the caller selected a build directory.
benchmark_build := $(or $(BUILD),build/vector-products)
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

benchmark:
	cmake -S . -B "$(benchmark_build)"
	+cmake --build "$(benchmark_build)" --target top_test
	ctest --test-dir "$(benchmark_build)" --verbose --no-tests=error -R '^top\.VectorProducts\.'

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
