#include "cpu.hpp"
#include "Vuncached.h"
#include "Vuncached___024root.h"
#include "Vwriteback.h"
#include "Vwriteback___024root.h"
#include "Vlevel2.h"
#include "Vlevel2___024root.h"
#include "Vlevel3.h"
#include "Vlevel3___024root.h"

#include <array>
#include <fstream>
#include <iostream>
#include <vector>

struct Workload {
    std::string name, program;
    unsigned bytes;
};

struct Result {
    uint64_t total;
    double cpi, hit_rate;
    bool has_cache;
    std::array<uint32_t, 32> registers;
    std::vector<uint8_t> memory;
};

template<class Model>
Result run(const Workload& w) {
    const bool pdf = w.program == "pdf";
    ModelRunner<Model> cpu(w.program, {.data = pdf ? SOURCE_DIR "/tb/reference/gaussian.mem" : ""});
    auto& root = *cpu.sim()->rootp;
    auto& ram = root.top__DOT__u_memory__DOT__u_data_mem__DOT__mem;
    std::array<unsigned, 256> bins{};
    uint32_t sum = 0;
    if (!pdf) {
        std::fill(std::begin(ram.m_storage), std::end(ram.m_storage), 0);
        // image_statistics reads log2(pixel count) just before the image.
        if (w.program == "image_statistics") ram[0xfffc] = w.bytes == 32768 ? 15 : 13;
        for (unsigned i = 0; i < w.bytes; ++i) {
            uint8_t pixel = (13 * i + i / 17) % 251 + 2;
            ram[0x10000 + i] = pixel;
            ++bins[pixel];
            sum += pixel;
        }
    }
    if (!cpu.run_to_label(pdf ? "display" : "_halt", 50000000, pdf ? 2 : 1))
        throw std::runtime_error(w.name + " timed out");

    Result r{};
    r.cpi = cpu.view().metrics().cpi;
    const auto cache = cpu.view().cache_perf();
    const uint64_t l1_hits = uint64_t(cache.load_hits) + cache.store_hits;
    const uint64_t lookups = l1_hits + cache.load_misses + cache.store_misses;
    r.has_cache = lookups != 0;
    const uint64_t hits = l1_hits + root.top__DOT__u_memory__DOT__lower_read_hits;
    r.hit_rate = r.has_cache ? 100.0 * hits / lookups : 0.0;
    for (unsigned i = 0; i < 32; ++i) r.registers[i] = cpu.view().reg(i);
    if (w.program == "bubble_sort" && r.registers[10] != 64)
        throw std::runtime_error("Bubble sort did not put all 64 values in order");
    if (w.program == "image_statistics") {
        unsigned mean = sum / w.bytes, above = 0;
        for (unsigned i = mean + 1; i < 256; ++i) above += bins[i];
        if (r.registers[10] != above || r.registers[11] != 2 || r.registers[12] != mean)
            throw std::runtime_error("Incorrect image statistics");
    }

    // Snapshot the registers at retirement, then let dirty lines reach RAM.
    cpu.sim()->flush = 1;
    cpu.sim().eval();
    for (unsigned elapsed = 0; !cpu.sim()->flush_done; ++elapsed) {
        if (elapsed == 10000000) throw std::runtime_error("Flush timed out");
        cpu.tick();
    }
    r.total = cpu.view().perf().cycles;
    r.memory.assign(std::begin(ram.m_storage), std::end(ram.m_storage));
    if (w.program == "pixel_histogram") {
        for (unsigned i = 0; i < 256; ++i)
            for (unsigned byte = 0; byte < 4; ++byte)
                if (ram[0x4000 + 4 * i + byte] != uint8_t(bins[i] >> (8 * byte)))
                    throw std::runtime_error("Incorrect histogram in RAM");
    }
    return r;
}

int main(int argc, char** argv) {
    std::ostringstream out;
    out << "# Data cache benchmarks\n\n"
        << "Each cell gives total cycles including flush, speedup versus uncached, CPI before flush, and total cache hit rate. "
        << "L1/L2/L3 hold 4/16/64 KiB with 16-byte lines. Lookups take " << L1_CYCLES
        << "/12/36 cycles, inter-cache transfers take one cycle, and RAM takes " << MEMORY_CYCLES
        << " cycles per word. Each cache scans one slot per cycle during the final flush.\n\n"
        << "Hit rate counts CPU load and store line requests served by any cache level. "
        << "An access across two lines counts twice.\n\n"
        << "| Program | Uncached | L1 | L1 + L2 | L1 + L2 + L3 |\n|---|---:|---:|---:|---:|\n";
    for (const Workload& w : std::array<Workload, 5>{{
        {"Bubble sort", "bubble_sort", 0},
        {"Image statistics 8 KiB", "image_statistics", 8192},
        {"Image statistics 32 KiB", "image_statistics", 32768},
        {"Pixel histogram", "pixel_histogram", 4096},
        {"Reference PDF Gaussian", "pdf", 0}}}) {
        std::array runs = {run<Vuncached>(w), run<Vwriteback>(w), run<Vlevel2>(w), run<Vlevel3>(w)};
        out << "| " << w.name;
        for (const auto& r : runs) {
            if (r.registers != runs[0].registers || r.memory != runs[0].memory)
                throw std::runtime_error(w.name + " differs from uncached CPU");
            out << " | " << r.total << " (" << std::fixed << std::setprecision(2)
                << double(runs[0].total) / r.total << "×, CPI " << r.cpi << ", ";
            if (r.has_cache) out << std::setprecision(1) << r.hit_rate << "% hit";
            else out << "N/A";
            out << ")";
        }
        out << " |\n";
    }
    out << "\n## What each program shows\n\n"
        << "- **Bubble sort** repeatedly compares and swaps neighbours in an array of 64 integers. "
           "The array fits in L1, so the CPU can reuse the same cache lines for reads and swaps.\n"
        << "- **Image statistics, 8 KiB** reads the same image in several passes. L2 can keep the image "
           "between passes, and adding L3 saves no further RAM reads.\n"
        << "- **Image statistics, 32 KiB** repeats those passes on a larger image. The image exceeds L2, "
           "and adding L3 cuts RAM reads by about two thirds.\n"
        << "- **Pixel histogram** updates the same counters repeatedly. Keeping the counters in L1 cuts "
           "RAM writes across repeated updates, including the final flush.\n"
        << "- **Reference PDF Gaussian** shows how the caches handle the reference program. L1 already "
           "cuts most of the RAM traffic, and the larger caches save little more.\n";
    std::cout << out.str();
    if (argc > 1) {
        std::ofstream file(argv[1]);
        if (!(file << out.str())) return 1;
    }
}
