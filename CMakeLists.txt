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

set(RISCV_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/testbench/runtime")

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

# Every program in testbench/asm and testbench/c -> build/programs/<name>/<name>.{elf,hex,dis},
# so tests can load any of them with +PROGRAM=. Names must be unique across both folders
# (and must not clash with inline programs from TestBench::build_program()).
set(PROGRAM_DIR "${CMAKE_BINARY_DIR}/programs")
file(GLOB ALL_PROGRAM_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/testbench/asm/*.S"
    "${CMAKE_SOURCE_DIR}/testbench/asm/*.s"
    "${CMAKE_SOURCE_DIR}/testbench/c/*.c")

set(ALL_PROGRAM_HEXES "")
foreach(source IN LISTS ALL_PROGRAM_SOURCES)
    get_filename_component(name "${source}" NAME_WE)
    set(out "${PROGRAM_DIR}/${name}/${name}")
    file(MAKE_DIRECTORY "${PROGRAM_DIR}/${name}")
    add_riscv_program("${source}" "${out}.elf" "${out}.hex" "${out}.dis")
    list(APPEND ALL_PROGRAM_HEXES "${out}.hex")
endforeach()
add_custom_target(programs DEPENDS ${ALL_PROGRAM_HEXES})

# Verilator + GoogleTest testbenches
if(BUILD_TESTING)
    find_package(verilator 5 HINTS $ENV{VERILATOR_ROOT})
    find_package(GTest)
    if(NOT verilator_FOUND OR NOT GTest_FOUND)
        message(FATAL_ERROR "Verilator 5 and GoogleTest are required. Run `make deps` to install them.")
    endif()
    find_package(Threads REQUIRED)
    include(GoogleTest)

    set(TESTBENCH_DIR "${CMAKE_SOURCE_DIR}/testbench")
    set(WAVES_DIR "${CMAKE_SOURCE_DIR}/build/waves")
    file(GLOB RTL_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/rtl/*.sv")
    # Package must compile before modules that import it
    list(REMOVE_ITEM RTL_SOURCES "${CMAKE_SOURCE_DIR}/rtl/types.sv")
    list(PREPEND RTL_SOURCES "${CMAKE_SOURCE_DIR}/rtl/types.sv")

    add_executable(f1_vbuddy EXCLUDE_FROM_ALL testbench/f1.cpp vbuddy/vbuddy_device.cpp)
    target_include_directories(f1_vbuddy PRIVATE vbuddy)
    target_compile_definitions(f1_vbuddy PRIVATE F1_HEX="${PROGRAM_DIR}/f1/f1.hex")
    verilate(f1_vbuddy SOURCES ${RTL_SOURCES} TOP_MODULE top PREFIX Vtop
        VERILATOR_ARGS -Wno-fatal)
    add_dependencies(f1_vbuddy programs)

    file(GLOB TEST_SOURCES CONFIGURE_DEPENDS "${TESTBENCH_DIR}/tests/*.cpp")
    file(GLOB TESTBENCH_COMMON_SOURCES CONFIGURE_DEPENDS "${TESTBENCH_DIR}/src/*.cpp")
    file(GLOB TEST_MODULE_DIRS LIST_DIRECTORIES true CONFIGURE_DEPENDS "${TESTBENCH_DIR}/tests/*")

    set(TEST_TARGETS "")
    foreach(dir IN LISTS TEST_MODULE_DIRS)
        if(NOT IS_DIRECTORY "${dir}")
            continue()               # skips test_bench.hpp etc.
        endif()
        get_filename_component(module "${dir}" NAME)   # folder name = RTL top module
        file(GLOB sources CONFIGURE_DEPENDS "${dir}/*.cpp")
        if(NOT sources)
            continue()
        endif()

        set(test_name "${module}_test")
        add_executable("${test_name}" ${sources})
        target_include_directories("${test_name}" PRIVATE "${TESTBENCH_DIR}/tests/include" "${dir}")
        target_link_libraries("${test_name}" PRIVATE GTest::gtest_main Threads::Threads)
        verilate("${test_name}"
            SOURCES ${RTL_SOURCES}
            TOP_MODULE "${module}"
            PREFIX Vdut
            TRACE_FST
            VERILATOR_ARGS --Wall -Wno-fatal -Wno-EOFNEWLINE)

        add_dependencies("${test_name}" programs)
        target_compile_definitions("${test_name}" PRIVATE
            PROGRAM_DIR="${PROGRAM_DIR}"
            RISCV_GCC="${RISCV_GCC}"
            RISCV_OBJCOPY="${RISCV_OBJCOPY}"
            RISCV_OBJDUMP="${RISCV_OBJDUMP}"
            RISCV_ELF_FLAGS="${RISCV_ELF_FLAGS_STR}"
            RISCV_HEX_FLAGS="${RISCV_HEX_FLAGS_STR}"
            RISCV_DIS_FLAGS="${RISCV_DIS_FLAGS_STR}"
            RISCV_HALT_SOURCE="${RISCV_RUNTIME_DIR}/halt.S"
            WAVES_DIR="${WAVES_DIR}/${module}"
        )

        # Register each gtest case as its own ctest entry, e.g. "top.CpuTestbench.CounterProgram".
        gtest_discover_tests("${test_name}"
            TEST_PREFIX "${module}."
            WORKING_DIRECTORY "${TESTBENCH_DIR}")

        list(APPEND TEST_TARGETS "${test_name}")
    endforeach()
    add_custom_target(tests DEPENDS ${TEST_TARGETS})
endif()
