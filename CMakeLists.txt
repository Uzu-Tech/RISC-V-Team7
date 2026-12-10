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
#   tb/reference/pdf.s                 lecturers' reference program (`make pdf`)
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

# Verilate one RTL module into the static library <module>_model (C++ class Vdut).
# USE_PLUSARGS lets the memories take +PROGRAM=/+DATA= instead of program.hex/data.hex
# (tb/doit.sh builds without it). rtl/ is on the include path for top.sv's `include "types.sv".
function(build_rtl_model target module prefix)
    add_library("${target}" STATIC)
    verilate("${target}"
        SOURCES ${RTL_SOURCES}
        INCLUDE_DIRS "${RTL_DIR}"
        TOP_MODULE "${module}"
        PREFIX ${prefix}
        TRACE_FST
        VERILATOR_ARGS --Wall -Wno-fatal -Wno-EOFNEWLINE -DUSE_PLUSARGS ${ARGN})
    target_link_libraries("${target}" PUBLIC sim_support Threads::Threads)
endfunction()

# The CPU, shared by the top testbench and the Vbuddy runner so it is only verilated once.
build_rtl_model(top_model top Vdut)

# Vbuddy runner for the F1 and PDF programs on the real board (`make f1` / `make pdf`).
add_executable(vbuddy_cpu
    "${CMAKE_SOURCE_DIR}/vbuddy/vbuddy_cpu.cpp"
    "${CMAKE_SOURCE_DIR}/vbuddy/vbuddy_device.cpp")
target_include_directories(vbuddy_cpu PRIVATE "${CMAKE_SOURCE_DIR}/vbuddy")
target_link_libraries(vbuddy_cpu PRIVATE top_model)

# Benchmark runner: performance counters for each program in bench/bench_cpu.cpp (`make bench`).
set(BENCH_L1_CYCLES 4 CACHE STRING "Cycles per L1 lookup")
set(BENCH_MEMORY_CYCLES 200 CACHE STRING "Cycles per 32-bit backing-memory read or write")
foreach(latency IN ITEMS BENCH_L1_CYCLES BENCH_MEMORY_CYCLES)
    if(NOT "${${latency}}" MATCHES "^[1-9][0-9]*$")
        message(FATAL_ERROR "${latency} must be a positive integer")
    endif()
endforeach()
set(bench_timing "-GL1_READ_CYCLES=${BENCH_L1_CYCLES}" "-GMEMORY_READ_CYCLES=${BENCH_MEMORY_CYCLES}")
build_rtl_model(bench_cached_model top Vdut "-GENABLE_DATA_CACHE=1" ${bench_timing})
build_rtl_model(bench_uncached_model top Vuncached "-GENABLE_DATA_CACHE=0" ${bench_timing})
add_executable(bench_cpu "${CMAKE_SOURCE_DIR}/bench/bench_cpu.cpp")
add_library(bench_models INTERFACE)
target_link_libraries(bench_models INTERFACE bench_cached_model bench_uncached_model)
function(add_queued_benchmark model cache forwarding)
    build_rtl_model(${model}_model top ${model} "-GENABLE_DATA_CACHE=${cache}"
        "-GENABLE_STORE_QUEUE=1" "-GSTORE_FORWARDING=${forwarding}" ${bench_timing})
    target_link_libraries(bench_models INTERFACE ${model}_model)
endfunction()
build_rtl_model(writeback_model top Vwriteback "-GWRITE_BACK=1" ${bench_timing})
target_link_libraries(bench_models INTERFACE writeback_model)
add_queued_benchmark(VuncachedQueue   0 0)
add_queued_benchmark(VuncachedForward 0 1)
add_queued_benchmark(VcachedQueue     1 0)
add_queued_benchmark(VcachedForward   1 1)
target_compile_definitions(bench_models INTERFACE L1_CYCLES=${BENCH_L1_CYCLES} MEMORY_CYCLES=${BENCH_MEMORY_CYCLES})
foreach(depth IN ITEMS 2 3)
    build_rtl_model(level${depth}_model top Vlevel${depth} "-GWRITE_BACK=1" "-GCACHE_LEVELS=${depth}" ${bench_timing})
    target_link_libraries(bench_cpu PRIVATE level${depth}_model)
endforeach()
target_link_libraries(bench_cpu PRIVATE bench_models)
target_compile_definitions(bench_cpu PRIVATE SOURCE_DIR="${CMAKE_SOURCE_DIR}")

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

    add_executable(bench_timing_test verification/bench_timing.cpp verification/store_queue.cpp verification/writeback.cpp verification/cache_hierarchy.cpp)
    target_include_directories(bench_timing_test PRIVATE bench)
    target_link_libraries(bench_timing_test PRIVATE bench_models level3_model GTest::gtest_main)
    gtest_discover_tests(bench_timing_test)
    set(TEST_TARGETS bench_timing_test)
    foreach(dir IN LISTS TEST_MODULE_DIRS)
        get_filename_component(module "${dir}" NAME)   # folder name = RTL top module
        file(GLOB sources CONFIGURE_DEPENDS "${dir}/*.cpp")
        if(NOT IS_DIRECTORY "${dir}" OR NOT sources)
            continue()
        endif()
        if(NOT TARGET "${module}_model")
            build_rtl_model("${module}_model" "${module}" Vdut)
        endif()

        set(test_name "${module}_test")
        add_executable("${test_name}" ${sources})
        target_include_directories("${test_name}" PRIVATE "${dir}")
        target_link_libraries("${test_name}" PRIVATE "${module}_model" GTest::gtest_main)
        target_compile_definitions("${test_name}" PRIVATE
            WAVES_DIR="${CMAKE_BINARY_DIR}/waves/${module}")

        gtest_discover_tests("${test_name}"
            TEST_PREFIX "${module}."
            WORKING_DIRECTORY "${VERIFICATION_DIR}")
        list(APPEND TEST_TARGETS "${test_name}")
    endforeach()
    add_custom_target(tests DEPENDS ${TEST_TARGETS})
endif()
