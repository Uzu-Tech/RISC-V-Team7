#include <cstdint>
#include <iostream>
#include <iterator>

#include "cpu.hpp"

namespace {
struct Vector {
    int x, y;
};

struct Example {
    Vector a, b;
    int dot, wedge;
};

constexpr Example examples[] = {
    {{3, 2},       {4, 5},        22,     7},
    {{4, 5},       {3, 2},        22,    -7},
    {{3, 2},       {6, 4},        26,     0},
    {{3, 2},       {-2, 3},        0,    13},
    {{0, 0},       {-4, 5},        0,     0},
    {{-3, -2},     {4, -5},       -2,    23},
    {{127, 127},   {-127, 127},    0, 32258},
    {{-127, -127}, {127, 127}, -32258,    0},
};

constexpr std::uint32_t input_base = 0x100;
constexpr std::uint32_t output_base = 0x200;

enum class Kernel : std::uint32_t { geometric = 0, matrix = 1, pack_matrix = 2 };

std::uint32_t pack_byte(int value, unsigned shift) {
    return std::uint32_t(std::uint8_t(value)) << shift;
}

std::uint32_t pack_vector(Vector vector) {
    return pack_byte(vector.x, 0) | pack_byte(vector.y, 8);
}
}  // namespace

class VectorProducts : public CpuTestbench {
protected:
    void check_loop(Kernel kernel, const std::string& label, const char* description,
                    std::size_t expected_cycles_per_pair) {
        SCOPED_TRACE(description);
        auto& sim = load_cpu("vector_products");
        auto& memory = sim->rootp->top__DOT__u_data_mem__DOT__mem;
        const auto write_word = [&memory](std::uint32_t address, std::uint32_t word) {
            for (unsigned i = 0; i < 4; ++i) {
                memory[address + i] = std::uint8_t(word >> (8 * i));
            }
        };
        const auto read_word = [&memory](std::uint32_t address) {
            std::uint32_t word = 0;
            for (unsigned i = 0; i < 4; ++i) {
                word |= std::uint32_t(memory[address + i]) << (8 * i);
            }
            return word;
        };

        constexpr auto pair_count = std::size(examples);
        write_word(0, static_cast<std::uint32_t>(kernel));
        write_word(4, pair_count);
        for (std::size_t i = 0; i < pair_count; ++i) {
            const auto& example = examples[i];
            auto first = pack_vector(example.a);
            if (kernel == Kernel::matrix) {
                first |= pack_byte(-example.a.y, 16) | pack_byte(example.a.x, 24);
            }
            write_word(input_base + 8 * i, first);
            write_word(input_base + 8 * i + 4, pack_vector(example.b));
            write_word(output_base + 4 * i, 0xffffffff);
        }

        const auto start = label_pc(label + "_loop");
        const auto end = label_pc(label + "_end");
        for (std::size_t i = 0; i < MAX_CYCLES && cpu().pc() != start; ++i) {
            sim.tick();
        }
        ASSERT_EQ(cpu().pc(), start) << "Benchmark loop was never reached";

        std::size_t cycles = 0;
        while (cycles < MAX_CYCLES && cpu().pc() != end) {
            sim.tick();
            ++cycles;
        }
        ASSERT_EQ(cpu().pc(), end) << "Benchmark loop did not finish";

        std::size_t mismatches = 0;
        for (std::size_t i = 0; i < pair_count; ++i) {
            const auto actual = read_word(output_base + 4 * i);
            const auto& example = examples[i];
            const auto expected = (std::uint32_t(std::uint16_t(example.wedge)) << 16)
                                | std::uint16_t(example.dot);
            mismatches += actual != expected;
            EXPECT_EQ(actual, expected) << "pair " << i << ": expected dot " << example.dot
                                        << ", wedge " << example.wedge;
        }
        std::cout << description << " | " << pair_count << " pairs | " << cycles
                  << " cycles | " << double(cycles) / pair_count << " cycles/pair | "
                  << mismatches << " mismatches\n";
        EXPECT_EQ(cycles, expected_cycles_per_pair * pair_count);
    }
};

TEST_F(VectorProducts, PrepackedOperands) {
    check_loop(Kernel::geometric, "geometric", "GPROD2", 7);
    check_loop(Kernel::matrix, "matrix", "MATVEC2 (prepacked)", 7);
}

TEST_F(VectorProducts, InputsAreTwoVectors) {
    check_loop(Kernel::geometric, "geometric", "GPROD2", 7);
    check_loop(Kernel::pack_matrix, "pack_matrix", "MATVEC2 (includes packing)", 14);
}
