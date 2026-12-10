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
set(RISCV_BENCH_ARCH rv32im CACHE STRING "RISC-V instruction set for the benchmarks")
if(NOT RISCV_BENCH_ARCH MATCHES "^(rv32i|rv32im)$")
    message(FATAL_ERROR "RISCV_BENCH_ARCH must be rv32i or rv32im")
endif()
set(RISCV_ELF_COMMON_FLAGS
    -mabi=ilp32 -O0 -g -fno-builtin
    -nostdlib -static -Wl,-Ttext=${RISCV_TEXT_BASE} -Wl,-e,${RISCV_TEXT_BASE})
set(RISCV_ELF_FLAGS -march=rv32i ${RISCV_ELF_COMMON_FLAGS})
set(RISCV_HEX_FLAGS -O verilog -j .text --change-addresses=-${RISCV_TEXT_BASE})
set(RISCV_DIS_FLAGS -f -d --source -m riscv)

# Space-separated copies of the flag lists, for passing to C++ as strings.
list(JOIN RISCV_ELF_FLAGS " " RISCV_ELF_FLAGS_STR)
list(JOIN RISCV_HEX_FLAGS " " RISCV_HEX_FLAGS_STR)
list(JOIN RISCV_DIS_FLAGS " " RISCV_DIS_FLAGS_STR)

# Compile one .c/.S file to an ELF, then to a $readmemh hex image and a disassembly.
# gcc handles both .c and .S; code is linked at address 0 with no C runtime.
function(add_riscv_program source elf hex dis arch)
    get_filename_component(name "${source}" NAME)

    set(start "")
    if(source MATCHES "\\.c$")
        set(start "${RISCV_RUNTIME_DIR}/start.S")
    endif()

    add_custom_command(
        OUTPUT "${elf}"
        COMMAND "${RISCV_GCC}" "-march=${arch}" ${RISCV_ELF_COMMON_FLAGS}
                -o "${elf}" ${start} "${source}" "${RISCV_RUNTIME_DIR}/halt.S"
                -lgcc
        DEPENDS "${source}" ${start} "${RISCV_RUNTIME_DIR}/halt.S" "${CMAKE_CURRENT_LIST_FILE}"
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
#   tb/reference/pdf.s                 lecturers' reference program (`make pdf`)
#   bench/programs                     benchmark programs (`make bench`)
set(PROGRAM_DIR "${CMAKE_BINARY_DIR}/programs")
file(GLOB ALL_PROGRAM_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/verification/asm/*.S"
    "${CMAKE_SOURCE_DIR}/verification/asm/*.s"
    "${CMAKE_SOURCE_DIR}/verification/c/*.c")
file(GLOB BENCH_PROGRAM_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/bench/programs/*.S"
    "${CMAKE_SOURCE_DIR}/bench/programs/*.c")
list(APPEND BENCH_PROGRAM_SOURCES
    "${CMAKE_SOURCE_DIR}/verification/c/fibonacci.c"
    "${CMAKE_SOURCE_DIR}/tb/f1/f1.S"
    "${CMAKE_SOURCE_DIR}/tb/reference/pdf.s")
list(APPEND ALL_PROGRAM_SOURCES ${BENCH_PROGRAM_SOURCES})
list(REMOVE_DUPLICATES ALL_PROGRAM_SOURCES)

set(ALL_PROGRAM_HEXES "")
foreach(source IN LISTS ALL_PROGRAM_SOURCES)
    get_filename_component(name "${source}" NAME_WE)
    set(out "${PROGRAM_DIR}/${name}/${name}")
    file(MAKE_DIRECTORY "${PROGRAM_DIR}/${name}")
    set(arch rv32i)
    if(source IN_LIST BENCH_PROGRAM_SOURCES)
        set(arch ${RISCV_BENCH_ARCH})
    endif()
    add_riscv_program("${source}" "${out}.elf" "${out}.hex" "${out}.dis" "${arch}")
    list(APPEND ALL_PROGRAM_HEXES "${out}.hex")
endforeach()
# Multi-file C programs (ML-KEM): verification/pqc/<name>/*.c -> build/programs/<name>/.
# Linked with pqc.ld instead of -Ttext, because the CPU can only load data from data memory:
# .text goes in instruction memory, .rodata/.data/.bss in data memory from 0x10000. Writes
#   <name>.hex       code, for instr_mem (+PROGRAM), addresses relative to RISCV_TEXT_BASE
#   <name>_data.hex  tables and initialised variables, for data_mem (+DATA), at their real
#                    addresses since data_mem indexes its array by address
# -O2 because ML-KEM at -O0 is far too slow to simulate; -msmall-data-limit=0 keeps globals out
# of gp-relative sections, so start_pqc.S doesn't need to set up gp.
set(PQC_ELF_FLAGS
    -mabi=ilp32 -O2 -g -ffreestanding -fno-builtin -nostdlib -static
    -msmall-data-limit=0 -T "${RISCV_RUNTIME_DIR}/pqc.ld")
set(PQC_RUNTIME "${RISCV_RUNTIME_DIR}/start_pqc.S" "${RISCV_RUNTIME_DIR}/halt.S")

function(add_pqc_program dir name arch)
    cmake_parse_arguments(PQC "" "" "DEFINES;EXTRA_SOURCES" ${ARGN})
    file(GLOB sources CONFIGURE_DEPENDS "${dir}/*.c" "${dir}/*.S")
    list(PREPEND sources ${PQC_EXTRA_SOURCES})
    file(GLOB headers CONFIGURE_DEPENDS "${dir}/*.h")
    set(out "${PROGRAM_DIR}/${name}/${name}")
    file(MAKE_DIRECTORY "${PROGRAM_DIR}/${name}")

    add_custom_command(
        OUTPUT "${out}.elf"
        COMMAND "${RISCV_GCC}" "-march=${arch}" ${PQC_ELF_FLAGS} ${PQC_DEFINES} -I "${dir}"
                -o "${out}.elf" ${PQC_RUNTIME} ${sources} -lgcc
        DEPENDS ${sources} ${headers} ${PQC_RUNTIME} "${RISCV_RUNTIME_DIR}/pqc.ld"
                "${CMAKE_CURRENT_LIST_FILE}"
        VERBATIM
        COMMENT "Compiling RISC-V program ${name} (pqc.ld)")
    add_custom_command(
        OUTPUT "${out}.hex" "${out}_data.hex" "${out}.dis"
        COMMAND "${RISCV_OBJCOPY}" ${RISCV_HEX_FLAGS} "${out}.elf" "${out}.hex"
        COMMAND "${RISCV_OBJCOPY}" -O verilog -j .rodata -j .data "${out}.elf" "${out}_data.hex"
        COMMAND "${RISCV_OBJDUMP}" ${RISCV_DIS_FLAGS} "${out}.elf" > "${out}.dis"
        DEPENDS "${out}.elf"
        COMMENT "Writing hex, data hex and disassembly for ${name}")
    set(PQC_HEX "${out}.hex" PARENT_SCOPE)
endfunction()

file(GLOB PQC_PROGRAM_DIRS LIST_DIRECTORIES true CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/verification/pqc/*")
foreach(dir IN LISTS PQC_PROGRAM_DIRS)
    if(IS_DIRECTORY "${dir}")
        get_filename_component(name "${dir}" NAME)
        if(name STREQUAL "mlkem")
            add_pqc_program("${dir}" "${name}" "${RISCV_BENCH_ARCH}")
            list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
            add_pqc_program("${dir}" "mlkem_modq" "${RISCV_BENCH_ARCH}" DEFINES -DPQC_MODQ)
            list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
            add_pqc_program("${dir}" "mlkem_ntt_modq" "${RISCV_BENCH_ARCH}" DEFINES -DPQC_MODQ -DPQC_MODQ_NTT)
            list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
            add_pqc_program("${dir}" "mlkem_keccak" "${RISCV_BENCH_ARCH}"
                DEFINES -DPQC_MODQ -DPQC_MODQ_NTT -DPQC_KECCAK)
            list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
            add_pqc_program("${dir}" "mlkem_keccak_rounds" "${RISCV_BENCH_ARCH}"
                DEFINES -DPQC_MODQ -DPQC_MODQ_NTT -DPQC_KECCAK_ROUNDS)
            list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
            if(RISCV_BENCH_ARCH STREQUAL "rv32i")
                add_pqc_program("${dir}" "mlkem_mul" rv32i
                    DEFINES -DPQC_MODQ -DPQC_MODQ_NTT -DPQC_KECCAK_ROUNDS -DPQC_BARRETT_MUL
                    EXTRA_SOURCES "${RISCV_RUNTIME_DIR}/muldi3.S")
                list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
            endif()
        else()
            add_pqc_program("${dir}" "${name}" rv32i)
            list(APPEND ALL_PROGRAM_HEXES "${PQC_HEX}")
        endif()
    endif()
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

# Verilate one RTL module into the static library <module>_model (C++ class Vdut).
# USE_PLUSARGS lets the memories take +PROGRAM=/+DATA= instead of program.hex/data.hex
# (tb/doit.sh builds without it). rtl/ is on the include path for top.sv's `include "types.sv".
function(add_rtl_model module)
    add_library("${module}_model" STATIC)
    verilate("${module}_model"
        SOURCES ${RTL_SOURCES}
        INCLUDE_DIRS "${RTL_DIR}"
        TOP_MODULE "${module}"
        PREFIX Vdut
        TRACE_FST
        VERILATOR_ARGS --Wall -Wno-fatal -Wno-EOFNEWLINE -DUSE_PLUSARGS)
    target_link_libraries("${module}_model" PUBLIC sim_support Threads::Threads)
endfunction()

# The CPU, shared by the top testbench and the Vbuddy runner so it is only verilated once.
add_rtl_model(top)

# Vbuddy runner for the F1 and PDF programs on the real board (`make f1` / `make pdf`).
add_executable(vbuddy_cpu
    "${CMAKE_SOURCE_DIR}/vbuddy/vbuddy_cpu.cpp"
    "${CMAKE_SOURCE_DIR}/vbuddy/vbuddy_device.cpp")
target_include_directories(vbuddy_cpu PRIVATE "${CMAKE_SOURCE_DIR}/vbuddy")
target_link_libraries(vbuddy_cpu PRIVATE top_model)

# Benchmark runner: performance counters for each program in bench/bench_cpu.cpp (`make bench`).
add_executable(bench_cpu "${CMAKE_SOURCE_DIR}/bench/bench_cpu.cpp")
target_link_libraries(bench_cpu PRIVATE top_model)
target_compile_definitions(bench_cpu PRIVATE
    SOURCE_DIR="${CMAKE_SOURCE_DIR}"
    RISCV_BENCH_ARCH="${RISCV_BENCH_ARCH}")
if(RISCV_BENCH_ARCH STREQUAL "rv32i")
    target_compile_definitions(bench_cpu PRIVATE BENCH_MLKEM_MUL)
endif()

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
            WAVES_DIR="${CMAKE_BINARY_DIR}/waves/${module}")

        if(module STREQUAL "modq")
            enable_language(C)
            target_sources("${test_name}" PRIVATE "${VERIFICATION_DIR}/pqc/mlkem/reduce.c")
            target_include_directories("${test_name}" PRIVATE "${VERIFICATION_DIR}/pqc/mlkem")
        endif()

        gtest_discover_tests("${test_name}"
            TEST_PREFIX "${module}."
            WORKING_DIRECTORY "${VERIFICATION_DIR}")
        list(APPEND TEST_TARGETS "${test_name}")
    endforeach()
    add_custom_target(tests DEPENDS ${TEST_TARGETS})
endif()
