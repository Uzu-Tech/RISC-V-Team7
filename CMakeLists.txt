cmake_minimum_required(VERSION 3.20...3.28)

project(risc_v_team7 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED True)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

include(CTest)  # also defines the BUILD_TESTING option

# Debian/Ubuntu ship riscv64-unknown-elf-*, Homebrew ships riscv64-elf-*.
find_program(RISCV_GCC NAMES riscv64-unknown-elf-gcc riscv64-elf-gcc)
if(NOT RISCV_GCC)
    message(FATAL_ERROR "RISC-V GCC toolchain not found. Run `make deps` to install it.")
endif()
get_filename_component(riscv_gcc_name "${RISCV_GCC}" NAME)
string(REGEX REPLACE "gcc$" "" RISCV_PREFIX "${riscv_gcc_name}")
find_program(RISCV_OBJCOPY "${RISCV_PREFIX}objcopy" REQUIRED)
find_program(RISCV_OBJDUMP "${RISCV_PREFIX}objdump" REQUIRED)

set(RISCV_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/verification/runtime")

set(RISCV_TEXT_BASE 0xBFC00000)
set(RISCV_ELF_FLAGS
    -march=rv32i -mabi=ilp32 -O0 -g -fno-builtin
    -nostdlib -static -Wl,-Ttext=${RISCV_TEXT_BASE} -Wl,-e,${RISCV_TEXT_BASE})
set(RISCV_HEX_FLAGS -O verilog -j .text --change-addresses=-${RISCV_TEXT_BASE})
set(RISCV_DIS_FLAGS -f -d --source -m riscv)

# Space-separated copies of the flag lists, for passing to C++ as strings.
list(JOIN RISCV_ELF_FLAGS " " RISCV_ELF_FLAGS_STR)
list(JOIN RISCV_HEX_FLAGS " " RISCV_HEX_FLAGS_STR)
list(JOIN RISCV_DIS_FLAGS " " RISCV_DIS_FLAGS_STR)

# Compile one .c/.S file to an ELF, then to a $readmemh hex image and a disassembly.
# gcc handles both .c and .S; code is linked at address 0 with no C runtime.
function(add_riscv_program source elf hex dis)
    get_filename_component(name "${source}" NAME)

    set(start "")
    if(source MATCHES "\\.c$")
        set(start "${RISCV_RUNTIME_DIR}/start.S")
    endif()

    add_custom_command(
        OUTPUT "${elf}"
        COMMAND "${RISCV_GCC}" ${RISCV_ELF_FLAGS}
                -o "${elf}" ${start} "${source}" "${RISCV_RUNTIME_DIR}/halt.S"
                -lgcc  # rv32i has no MUL/DIV: C's * and / call libgcc's __mulsi3 / __divsi3
        DEPENDS "${source}" ${start} "${RISCV_RUNTIME_DIR}/halt.S"
        VERBATIM
        COMMENT "Compiling RISC-V program ${name}")
    add_custom_command(
        OUTPUT "${hex}" "${dis}"
        # Hex addresses are written relative to RISCV_TEXT_BASE to match instr_mem's zero-based array.
        COMMAND "${RISCV_OBJCOPY}" ${RISCV_HEX_FLAGS} "${elf}" "${hex}"
        COMMAND "${RISCV_OBJDUMP}" ${RISCV_DIS_FLAGS} "${elf}" > "${dis}"
        DEPENDS "${elf}"
        COMMENT "Writing hex and disassembly for ${name}")
endfunction()

# Every program -> build/programs/<name>/<name>.{elf,hex,dis}, loaded by name with
# Program::program_path() / +PROGRAM=. Names must be unique across all these folders
# (and must not clash with inline programs from Program::build_program()).
#   verification/asm, verification/c   our test programs
#   tb/f1/f1.S                         F1 program (`make f1`, also tested in verification/tests/top)
#   tb/reference/pdf.s                 the given reference program (`make pdf`)
#   bench/programs                     benchmark programs (`make bench`)
set(PROGRAM_DIR "${CMAKE_BINARY_DIR}/programs")
file(GLOB ALL_PROGRAM_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/verification/asm/*.S"
    "${CMAKE_SOURCE_DIR}/verification/asm/*.s"
    "${CMAKE_SOURCE_DIR}/verification/c/*.c"
    "${CMAKE_SOURCE_DIR}/bench/programs/*.S"
    "${CMAKE_SOURCE_DIR}/bench/programs/*.c")
list(APPEND ALL_PROGRAM_SOURCES
    "${CMAKE_SOURCE_DIR}/tb/f1/f1.S"
    "${CMAKE_SOURCE_DIR}/tb/reference/pdf.s")

set(ALL_PROGRAM_HEXES "")
foreach(source IN LISTS ALL_PROGRAM_SOURCES)
    get_filename_component(name "${source}" NAME_WE)
    set(out "${PROGRAM_DIR}/${name}/${name}")
    file(MAKE_DIRECTORY "${PROGRAM_DIR}/${name}")
    add_riscv_program("${source}" "${out}.elf" "${out}.hex" "${out}.dis")
    list(APPEND ALL_PROGRAM_HEXES "${out}.hex")
endforeach()
add_custom_target(programs DEPENDS ${ALL_PROGRAM_HEXES})

# Shared C++ helpers in include/ (simulator, CPU view, program loading), used by the
# testbenches and the Vbuddy runner. Linking this also builds the programs first.
add_library(sim_support INTERFACE)
target_include_directories(sim_support INTERFACE "${CMAKE_SOURCE_DIR}/include")
target_compile_definitions(sim_support INTERFACE
    PROGRAM_DIR="${PROGRAM_DIR}"
    RISCV_GCC="${RISCV_GCC}"
    RISCV_OBJCOPY="${RISCV_OBJCOPY}"
    RISCV_OBJDUMP="${RISCV_OBJDUMP}"
    RISCV_ELF_FLAGS="${RISCV_ELF_FLAGS_STR}"
    RISCV_HEX_FLAGS="${RISCV_HEX_FLAGS_STR}"
    RISCV_DIS_FLAGS="${RISCV_DIS_FLAGS_STR}"
    RISCV_HALT_SOURCE="${RISCV_RUNTIME_DIR}/halt.S")
add_dependencies(sim_support programs)

find_package(verilator 5 HINTS $ENV{VERILATOR_ROOT})
if(NOT verilator_FOUND)
    message(FATAL_ERROR "Verilator 5 is required. Run `make deps` to install it.")
endif()
find_package(Threads REQUIRED)

set(RTL_DIR "${CMAKE_SOURCE_DIR}/rtl")
file(GLOB RTL_SOURCES CONFIGURE_DEPENDS "${RTL_DIR}/*.sv")
# Package must compile before modules that import it
list(REMOVE_ITEM RTL_SOURCES "${RTL_DIR}/types.sv")
list(PREPEND RTL_SOURCES "${RTL_DIR}/types.sv")

# Branch predictors: every name rtl/branch_predictor.sv implements. Add a name here when you
# add a predictor there. BP picks the one the CPU is built with (tests, Vbuddy, `make bench`);
# `make bench-bp` compares the ones in BP_COMPARE (empty: all of them).
set(BP_KINDS not_taken btfn bimodal gshare)
set(BP "not_taken" CACHE STRING "Branch predictor the CPU is built with")
set_property(CACHE BP PROPERTY STRINGS ${BP_KINDS})
set(BP_COMPARE "" CACHE STRING "Branch predictors make bench-bp compares (empty: all)")
separate_arguments(BP_COMPARE_LIST UNIX_COMMAND "${BP_COMPARE}")  # `make` passes a space-separated list
if(NOT BP_COMPARE_LIST)
    set(BP_COMPARE_LIST ${BP_KINDS})
endif()
list(JOIN BP_KINDS ", " bp_names)
foreach(bp IN LISTS BP BP_COMPARE_LIST)
    if(NOT bp IN_LIST BP_KINDS)
        message(FATAL_ERROR "Unknown branch predictor '${bp}'. Choose from: ${bp_names}")
    endif()
endforeach()

# Verilate one RTL module into <target> as C++ class <prefix>; extra arguments go to Verilator.
# USE_PLUSARGS lets the memories take +PROGRAM=/+DATA= instead of program.hex/data.hex
# (tb/doit.sh builds without it). rtl/ is on the include path for top.sv's `include "types.sv".
function(verilate_rtl target module prefix)
    verilate("${target}"
        SOURCES ${RTL_SOURCES}
        INCLUDE_DIRS "${RTL_DIR}"
        TOP_MODULE "${module}"
        PREFIX "${prefix}"
        TRACE_FST
        VERILATOR_ARGS --Wall -Wno-fatal -Wno-EOFNEWLINE -DUSE_PLUSARGS ${ARGN})
endfunction()

# The static library <module>_model (C++ class Vdut); extra arguments go to Verilator.
function(add_rtl_model module)
    add_library("${module}_model" STATIC)
    verilate_rtl("${module}_model" "${module}" Vdut ${ARGN})
    target_link_libraries("${module}_model" PUBLIC sim_support Threads::Threads)
endfunction()

# Other top.sv parameters for the CPU, e.g. the cache's memory latency:
# -DCPU_PARAMS="-GL1_READ_CYCLES=4 -GMEMORY_READ_CYCLES=200" (`make ... CPU_PARAMS="..."`).
set(CPU_PARAMS "" CACHE STRING "Extra -G<param>=<value> arguments for the CPU (top.sv)")
separate_arguments(cpu_params UNIX_COMMAND "${CPU_PARAMS}")

# The CPU with predictor BP, shared by the top testbench, the Vbuddy runner and bench_cpu so it
# is only verilated once.
add_rtl_model(top "-GBP_TYPE=\"${BP}\"" ${cpu_params})

# Vbuddy runner for the F1 and PDF programs on the real board (`make f1` / `make pdf`).
add_executable(vbuddy_cpu
    "${CMAKE_SOURCE_DIR}/vbuddy/vbuddy_cpu.cpp"
    "${CMAKE_SOURCE_DIR}/vbuddy/vbuddy_device.cpp")
target_include_directories(vbuddy_cpu PRIVATE "${CMAKE_SOURCE_DIR}/vbuddy")
target_link_libraries(vbuddy_cpu PRIVATE top_model)

# Benchmark runners, both from bench/bench_cpu.cpp. Each gets a generated bench_models.hpp that
# lists the CPU models it holds as BENCH_MODELS(X): X(<model class>, "<predictor>") per model.
#   bench_cpu  the CPU as built (predictor BP)                     `make bench`
#   bench_bp   one CPU per predictor in BP_COMPARE, class Vtop_<bp>  `make bench-bp`
function(add_bench target header)
    set(dir "${CMAKE_BINARY_DIR}/bench/${target}")
    file(GENERATE OUTPUT "${dir}/bench_models.hpp" CONTENT "// Generated by CMakeLists.txt (add_bench).
#pragma once
${header}")
    add_executable("${target}" "${CMAKE_SOURCE_DIR}/bench/bench_cpu.cpp")
    target_include_directories("${target}" PRIVATE "${dir}")
    target_compile_definitions("${target}" PRIVATE SOURCE_DIR="${CMAKE_SOURCE_DIR}")
endfunction()

add_bench(bench_cpu "#define BENCH_MODELS(X) X(Vdut, \"${BP}\")\n")
target_link_libraries(bench_cpu PRIVATE top_model)

add_library(bp_models STATIC)
target_link_libraries(bp_models PUBLIC sim_support Threads::Threads)
set(bp_includes "")
set(bp_entries "")
foreach(bp IN LISTS BP_COMPARE_LIST)
    verilate_rtl(bp_models top "Vtop_${bp}" "-GBP_TYPE=\"${bp}\"" ${cpu_params})
    string(APPEND bp_includes "#include \"Vtop_${bp}.h\"\n#include \"Vtop_${bp}___024root.h\"\n")
    string(APPEND bp_entries " X(Vtop_${bp}, \"${bp}\")")
endforeach()
add_bench(bench_bp "${bp_includes}#define BENCH_COMPARE 1\n#define BENCH_MODELS(X)${bp_entries}\n")
target_link_libraries(bench_bp PRIVATE bp_models)

# `make bench-opt`: one CPU per optimisation, each adding one to the step before, on slow memory
# (Ankit's cache benchmark latencies) so the cache's effect shows. Each step: label|predictor|params.
set(OPT_MEMORY "-GL1_READ_CYCLES=4 -GMEMORY_READ_CYCLES=200")
set(OPT_STEPS
    "No cache, not-taken|not_taken|-GENABLE_DATA_CACHE=0"
    "+ L1 cache, write-through|not_taken|-GENABLE_DATA_CACHE=1 -GWRITE_BACK=0 -GCACHE_LEVELS=1"
    "+ write-back|not_taken|-GWRITE_BACK=1 -GCACHE_LEVELS=1"
    "+ gshare predictor|gshare|-GWRITE_BACK=1 -GCACHE_LEVELS=1")
add_library(opt_models STATIC)
target_link_libraries(opt_models PUBLIC sim_support Threads::Threads)
set(opt_includes "")
set(opt_entries "")
set(opt_step 0)
foreach(entry IN LISTS OPT_STEPS)
    string(REPLACE "|" ";" fields "${entry}")
    list(GET fields 0 label)
    list(GET fields 1 bp)
    list(GET fields 2 params)
    separate_arguments(params UNIX_COMMAND "${params} ${OPT_MEMORY}")
    verilate_rtl(opt_models top "Vopt_${opt_step}" "-GBP_TYPE=\"${bp}\"" ${params})
    string(APPEND opt_includes "#include \"Vopt_${opt_step}.h\"\n#include \"Vopt_${opt_step}___024root.h\"\n")
    string(APPEND opt_entries " X(Vopt_${opt_step}, \"${label}\")")
    math(EXPR opt_step "${opt_step} + 1")
endforeach()
add_bench(bench_opt "${opt_includes}#define BENCH_STEPS 1\n#define BENCH_MODELS(X)${opt_entries}\n")
target_link_libraries(bench_opt PRIVATE opt_models)

# GoogleTest testbenches: verification/tests/<module>/*.cpp -> <module>_test, with <module> as the
# verilated top. Each gtest case is its own ctest entry, e.g. "top.CpuIntegration.F1Lights...".
if(BUILD_TESTING)
    find_package(GTest)
    if(NOT GTest_FOUND)
        message(FATAL_ERROR "GoogleTest is required. Run `make deps` to install it.")
    endif()
    include(GoogleTest)

    set(VERIFICATION_DIR "${CMAKE_SOURCE_DIR}/verification")
    file(GLOB TEST_MODULE_DIRS LIST_DIRECTORIES true CONFIGURE_DEPENDS "${VERIFICATION_DIR}/tests/*")

    set(TEST_TARGETS "")
    foreach(dir IN LISTS TEST_MODULE_DIRS)
        get_filename_component(module "${dir}" NAME)   # folder name = RTL top module
        file(GLOB sources CONFIGURE_DEPENDS "${dir}/*.cpp")
        if(NOT IS_DIRECTORY "${dir}" OR NOT sources)
            continue()
        endif()
        if(NOT TARGET "${module}_model")
            add_rtl_model("${module}")
        endif()

        set(test_name "${module}_test")
        add_executable("${test_name}" ${sources})
        target_include_directories("${test_name}" PRIVATE "${dir}")
        target_link_libraries("${test_name}" PRIVATE "${module}_model" GTest::gtest_main)
        target_compile_definitions("${test_name}" PRIVATE
            WAVES_DIR="${CMAKE_BINARY_DIR}/waves/${module}"
            SOURCE_DIR="${CMAKE_SOURCE_DIR}")

        gtest_discover_tests("${test_name}"
            TEST_PREFIX "${module}."
            WORKING_DIRECTORY "${VERIFICATION_DIR}")
        list(APPEND TEST_TARGETS "${test_name}")
    endforeach()
    add_custom_target(tests DEPENDS ${TEST_TARGETS})
endif()
