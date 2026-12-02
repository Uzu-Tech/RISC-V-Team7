#pragma once

#include <filesystem>
#include <string>
#include <format>
#include <fstream>

#ifdef PROGRAM_DIR
namespace Program {
// Every program's files live together in build/programs/<name>/<name>.{S,elf,hex,dis}.
struct ProgramFiles {
    std::filesystem::path dir, src, elf, hex, dis;
};

inline ProgramFiles program_files(const std::string& name) {
    const auto dir = std::filesystem::path(PROGRAM_DIR) / name;
    const auto base = dir / name;
    return {dir, base.string() + ".S", base.string() + ".elf",
            base.string() + ".hex", base.string() + ".dis"};
}

// Hex path of a program built from testbench/asm or testbench/c, e.g. program_path("program").
// Throws if it doesn't exist: Verilator only warns on a missing $readmemh file.
inline std::string program_path(const std::string& name) {
    const auto hex = program_files(name).hex;
    if (!std::filesystem::exists(hex))
        throw std::runtime_error(std::format(
            "No program '{}' (expected {}). Add testbench/asm/{}.S or testbench/c/{}.c",
            name, hex.string(), name, name));
    return hex.string();
}

// Assemble inline RISC-V assembly into build/programs/<name>/ and return the hex path.
// A halt loop is appended (clobbers t6). Use a name that no testbench/asm or testbench/c file has.
inline std::string build_program(const std::string& name, const std::string& inline_asm) {
    const auto files = program_files(name);
    std::filesystem::create_directories(files.dir);

    {
        std::ofstream out{files.src};
        if (!out) throw std::runtime_error(std::format("Can't open {}", files.src.string()));
        out << ".text\n" << inline_asm;
    }  // closed (and flushed) before gcc reads it

    const auto run = [](const std::string& cmd) {
        if (std::system(cmd.c_str()) != 0) throw std::runtime_error("Failed: " + cmd);
    };
    run(std::format("'{}' {} -o '{}' '{}' '{}'", RISCV_GCC, RISCV_ELF_FLAGS,
                    files.elf.string(), files.src.string(), RISCV_HALT_SOURCE));
    run(std::format("'{}' {} '{}' '{}'", RISCV_OBJCOPY, RISCV_HEX_FLAGS,
                    files.elf.string(), files.hex.string()));
    run(std::format("'{}' {} '{}' > '{}'", RISCV_OBJDUMP, RISCV_DIS_FLAGS,
                    files.elf.string(), files.dis.string()));

    return files.hex.string();
}
}
#endif