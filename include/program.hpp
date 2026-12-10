#pragma once

#include <filesystem>
#include <cstdint>
#include <string>
#include <cstdlib>
#include <stdexcept>
#include <fstream>

// PROGRAM_DIR and the RISCV_* toolchain macros come from the riscv_programs CMake target.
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

// Hex path of a program built from verification/asm or verification/c (or tb/), e.g. program_path("program").
// Throws if it doesn't exist: Verilator only warns on a missing $readmemh file.
inline std::string program_path(const std::string& name) {
    const auto hex = program_files(name).hex;
    if (!std::filesystem::exists(hex))
        throw std::runtime_error("No program '" + name + "' (expected " + hex.string() +
            "). Add verification/asm/" + name + ".S or verification/c/" + name + ".c");
    return hex.string();
}

// Data-memory image of a program built from verification/pqc/<name>/ (tables and initialised
// variables, loaded with +DATA=), or "" if it has none, so data_mem falls back to data.hex.
inline std::string data_path(const std::string& name) {
    const auto data = program_files(name).dir / (name + "_data.hex");
    return std::filesystem::exists(data) ? data.string() : "";
}

// objdump emits named text labels as "bfc00000 <label>:".
inline std::uint32_t symbol_address(const std::string& name, const std::string& label) {
    const auto path = program_files(name).dis;
    std::ifstream dis(path);
    if (!dis) throw std::runtime_error("Cannot read " + path.string());
    const std::string suffix = " <" + label + ">:";
    for (std::string line; std::getline(dis, line);) {
        if (line.ends_with(suffix)) {
            return static_cast<std::uint32_t>(std::stoul(line, nullptr, 16));
        }
    }
    throw std::runtime_error("Missing label '" + label + "' in " + path.string());
}

// Assemble inline RISC-V assembly into build/programs/<name>/ and return the hex path.
// A halt loop is appended. Use a name that no verification/asm or verification/c file has.
inline std::string build_program(const std::string& name, const std::string& inline_asm) {
    const auto files = program_files(name);
    std::filesystem::create_directories(files.dir);

    {
        std::ofstream out{files.src};
        if (!out) throw std::runtime_error("Can't open " + files.src.string());
        out << ".text\n" << inline_asm;
    }  // closed (and flushed) before gcc reads it

    const auto run = [](const std::string& cmd) {
        if (std::system(cmd.c_str()) != 0) throw std::runtime_error("Failed: " + cmd);
    };
    const auto quote = [](const std::filesystem::path& path) {
        std::string result = "'";
        for (char ch : path.string()) {
            if (ch == '\'') result += "'\\''";
            else result += ch;
        }
        return result + "'";
    };
    run(quote(RISCV_GCC) + " " RISCV_ELF_FLAGS " -o " + quote(files.elf) + " " +
        quote(files.src) + " " + quote(RISCV_HALT_SOURCE));
    run(quote(RISCV_OBJCOPY) + " " RISCV_HEX_FLAGS " " + quote(files.elf) + " " + quote(files.hex));
    run(quote(RISCV_OBJDUMP) + " " RISCV_DIS_FLAGS " " + quote(files.elf) + " > " + quote(files.dis));

    return files.hex.string();
}
}  // namespace Program
