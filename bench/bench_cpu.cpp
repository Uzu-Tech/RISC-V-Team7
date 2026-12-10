// Runs each benchmark program on the CPU (rtl/top.sv) and reports its performance counters
// (rtl/perf_counter.sv, read through CpuView::perf() / metrics() in include/cpu.hpp).
//
//   bench_cpu [results.md]       the CPU as built          (`make bench` writes bench/results.md)
//   bench_bp  [results.md]       one CPU per predictor     (`make bench-bp` writes bench/bp_results.md)
//   bench_opt [results.md]       one CPU per optimisation  (`make bench-opt` writes bench/opt_results.md)
//
// All are built from this file: the CPU models each one holds come from its generated
// bench_models.hpp (see add_bench in CMakeLists.txt). bench_cpu reports every counter;
// bench_bp (BENCH_COMPARE) reports only the branch prediction metrics, side by side;
// bench_opt (BENCH_STEPS) reports the CPI after each optimisation (OPT_STEPS in CMakeLists.txt).
//
// Separate from the tests in verification/: nothing here passes or fails on timing, but a
// benchmark whose a0 does not match its expected result is marked, so a broken run is not
// reported as real numbers. To add a benchmark, put the program in bench/programs/ (or use an
// existing one) and add a row to BENCHMARKS.

#include <cstdint>
#include <ctime>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

#include "bench_models.hpp"
#include "cpu.hpp"

namespace {

struct Benchmark {
    std::string name;                          // row label in the results
    std::string program;                       // build/programs/<program>/<program>.hex
    std::string data;                          // loaded at 0x10000, relative to the repo ("" for none)
    std::string stop_label;                    // stop when the instruction at this label is about
    unsigned stop_count;                       // to retire for the stop_count-th time
    std::optional<std::uint32_t> expected_a0;  // checked at the stop point, if given
    std::string description;
    bool check_only = false;                   // a given program (f1, pdf): `make bench-bp` reports
                                               // it on its own, outside the comparison and its average
};

// _halt is the halt loop appended to every program (verification/runtime/halt.S).
const std::vector<Benchmark> BENCHMARKS = {
    {"f1", "f1", "", "s0", 2, std::nullopt,
     "F1 lights (tb/f1/f1.S): one full light sequence and random hold", true},
    {"pdf gaussian", "pdf", "tb/reference/gaussian.mem", "display", 2, std::nullopt,
     "Reference pdf (tb/reference/pdf.s): init, build and one display pass", true},
    {"pdf noisy", "pdf", "tb/reference/noisy.mem", "display", 2, std::nullopt,
     "As above on noisy.mem", true},
    {"pdf triangle", "pdf", "tb/reference/triangle.mem", "display", 2, std::nullopt,
     "As above on triangle.mem", true},
    {"bubble_sort", "bubble_sort", "", "_halt", 1, 64,
     "Bubble sort of 64 shuffled values (bench/programs): data-dependent branches"},
    {"box_blur", "box_blur", "", "_halt", 1, 3388,
     "3x3 box blur of an 8x8 grid (bench/programs): nested loops and a biased bounds check"},
    {"branch_patterns", "branch_patterns", "", "_halt", 1, 2563,
     "Loop of ifs that are biased, alternate, repeat or depend on each other (bench/programs)"},
    {"fibonacci", "fibonacci", "", "_halt", 1, 55,
     "Recursive fib(10) (verification/c): calls and returns, for the return address stack"},
};

constexpr std::size_t MAX_CYCLES = 50'000'000;

struct Result {
    Perf perf;
    Metrics metrics;
    std::uint32_t a0;
    std::string status;  // "ok", "timeout" or an a0 mismatch
};

template <typename Model>
Result run(const Benchmark& bench) {
    CpuRunnerOf<Model> cpu(bench.program,
                  {.data = bench.data.empty() ? "" : std::string(SOURCE_DIR "/") + bench.data});
    const bool finished = cpu.run_to_label(bench.stop_label, MAX_CYCLES, bench.stop_count);

    const std::uint32_t a0 = cpu.sim()->a0;
    std::string status = "ok";
    if (!finished) status = "timeout";
    else if (bench.expected_a0 && a0 != *bench.expected_a0)
        status = "a0 should be " + hex32(*bench.expected_a0);
    return {cpu.view().perf(), cpu.view().metrics(), a0, status};
}

std::string fixed(double value, int places) {
    std::ostringstream out;
    out << std::fixed << std::setprecision(places) << value;
    return out.str();
}

std::string percent(double fraction) { return fixed(100.0 * fraction, 1) + "%"; }

std::string now() {
    const std::time_t t = std::time(nullptr);
    char buf[32];
    std::strftime(buf, sizeof buf, "%Y-%m-%d %H:%M", std::localtime(&t));
    return buf;
}

// Markdown, so the file can be linked from the README and still reads well in a terminal.
// Every benchmark's results on one CPU model (a predictor, or an optimisation step).
struct ModelRun {
    std::string name;
    std::vector<Result> results;  // in BENCHMARKS order
};

std::string benchmark_list() {
    std::ostringstream out;
    out << "\n## Benchmarks\n\n| Benchmark | Program | Stops at | What it measures |\n|---|---|---|---|\n";
    for (const auto& bench : BENCHMARKS) {
        out << "| " << bench.name << " | " << bench.program << " | `" << bench.stop_label << "`"
            << (bench.stop_count > 1 ? " (time " + std::to_string(bench.stop_count) + ")" : "")
            << " | " << bench.description << " |\n";
    }
    return out.str();
}

// One predictor: every counter.
std::string report(const ModelRun& run) {
    std::ostringstream out;
    out << "# Benchmark results\n\n"
        << "Generated by bench/bench_cpu.cpp on " << now() << ".\n"
        << "Branch predictor: `" << run.name << "` (choose with `make bench BP=<name>`).\n"
        << "Counts come from rtl/perf_counter.sv, from reset until the stop point.\n\n"
        << "| Benchmark | Cycles | Instructions | CPI | Branches | Mispredicts | Branch accuracy "
           "| Load-use stalls | Stall CPI | Flush CPI | a0 | Status |\n"
        << "|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|\n";
    for (std::size_t i = 0; i < BENCHMARKS.size(); ++i) {
        const auto& bench = BENCHMARKS[i];
        const auto& r = run.results[i];
        out << "| " << bench.name << " | " << r.perf.cycles << " | " << r.perf.instrs_retired
            << " | " << fixed(r.metrics.cpi, 3) << " | " << r.perf.branches << " | "
            << r.perf.mispredicts << " | " << percent(r.metrics.branch_acc) << " | "
            << r.perf.stalls << " | " << fixed(r.metrics.stall_cpi, 3) << " | "
            << fixed(r.metrics.flush_cpi, 3) << " | " << hex32(r.a0) << " | " << r.status << " |\n";
    }
    out << benchmark_list();
    return out.str();
}

// Predictor comparison: only the branch prediction metrics, one table per metric with a
// column per predictor. The Average row weights every benchmark equally, so a long run does
// not outweigh a short one. The given programs (check_only) are reported separately at
// the end, as a check, and left out of the tables and averages. A run that did not reach its
// stop point or got the wrong a0 is marked, so its numbers are not taken as real.
std::string comparison(const std::vector<ModelRun>& runs) {
    struct Measure {
        std::string title, note;
        double (*value)(const Perf&);
        std::string (*format)(double);
    };
    const std::vector<Measure> measures = {
        {"Branch accuracy", "Branches and jumps where Fetch took the right path. Higher is better.",
         [](const Perf& p) { return p.branches ? 1.0 - double(p.mispredicts) / p.branches : 1.0; },
         [](double v) { return percent(v); }},
        {"MPKI", "Mispredicts per 1000 instructions. Lower is better.",
         [](const Perf& p) { return 1000.0 * p.mispredicts / p.instrs_retired; },
         [](double v) { return fixed(v, 2); }},
        {"Flush CPI", "CPI lost to mispredicts: each one flushes two wrong-path instructions. Lower is better.",
         [](const Perf& p) { return 2.0 * p.mispredicts / p.instrs_retired; },
         [](double v) { return fixed(v, 3); }},
    };

    auto cell = [](const Measure& m, const Result& r) {
        return m.format(m.value(r.perf)) + (r.status == "ok" ? "" : " (" + r.status + ")");
    };
    auto header = [&](std::ostringstream& out, const std::string& first, bool branches) {
        out << "| " << first << " |" << (branches ? " Branches |" : "");
        for (const auto& run : runs) out << " `" << run.name << "` |";
        out << "\n|---|" << (branches ? "--:|" : "");
        for (std::size_t i = 0; i < runs.size(); ++i) out << "--:|";
        out << '\n';
    };

    std::ostringstream out;
    out << "# Branch predictor comparison\n\n"
        << "Generated by `make bench-bp` (bench/bench_cpu.cpp) on " << now() << ".\n"
        << "Counts come from rtl/perf_counter.sv, from reset until each benchmark's stop point;\n"
        << "bench/results.md describes the benchmarks.\n";

    for (std::size_t m = 0; m < measures.size(); ++m) {
        const auto& measure = measures[m];
        const bool branches = m == 0;  // the same on every predictor: it depends on the program
        out << "\n## " << measure.title << "\n\n" << measure.note << "\n\n";
        header(out, "Benchmark", branches);

        std::vector<double> sums(runs.size(), 0.0);
        unsigned count = 0;
        for (std::size_t b = 0; b < BENCHMARKS.size(); ++b) {
            if (BENCHMARKS[b].check_only) continue;
            ++count;
            out << "| " << BENCHMARKS[b].name << " |";
            if (branches) out << ' ' << runs.front().results[b].perf.branches << " |";
            for (std::size_t i = 0; i < runs.size(); ++i) {
                out << ' ' << cell(measure, runs[i].results[b]) << " |";
                sums[i] += measure.value(runs[i].results[b].perf);
            }
            out << '\n';
        }
        out << "| **Average** |" << (branches ? " |" : "");
        for (double sum : sums) out << " **" << measure.format(sum / count) << "** |";
        out << '\n';
    }

    out << "\n## Check: given programs\n\n"
        << "Branch accuracy on the F1 lights (tb/f1/f1.S) and the reference pdf program\n"
        << "(tb/reference/pdf.s), to make sure a predictor also does well on them. Not part of the\n"
        << "comparison above.\n\n";
    header(out, "Program", true);
    for (std::size_t b = 0; b < BENCHMARKS.size(); ++b) {
        if (!BENCHMARKS[b].check_only) continue;
        out << "| " << BENCHMARKS[b].name << " | " << runs.front().results[b].perf.branches << " |";
        for (const auto& run : runs) out << ' ' << cell(measures.front(), run.results[b]) << " |";
        out << '\n';
    }
    return out.str();
}

// Optimisation steps: CPI with a column per step, each adding one optimisation to the step
// before, then the average and the speedup over the first step. Averages weight every benchmark
// equally and leave out the given programs, which are listed after as a check.
std::string steps(const std::vector<ModelRun>& runs) {
    auto cpi_cell = [](const Result& r) {
        return fixed(r.metrics.cpi, 2) + (r.status == "ok" ? "" : " (" + r.status + ")");
    };
    auto header = [&](std::ostringstream& out, const std::string& first) {
        out << "| " << first << " |";
        for (const auto& run : runs) out << ' ' << run.name << " |";
        out << "\n|---|";
        for (std::size_t i = 0; i < runs.size(); ++i) out << "--:|";
        out << '\n';
    };

    std::ostringstream out;
    out << "# What each optimisation adds\n\n"
        << "Generated by `make bench-opt` (bench/bench_cpu.cpp) on " << now() << ".\n"
        << "Each column adds one optimisation to the column before (OPT_STEPS in CMakeLists.txt).\n"
        << "Memory is slow, as in the data cache benchmarks: an L1 lookup takes 4 cycles and main\n"
        << "memory 200 cycles per word. Every predictor includes the return address stack.\n\n"
        << "## Cycles per instruction\n\nLower is better.\n\n";
    header(out, "Benchmark");

    std::vector<double> sums(runs.size(), 0.0);
    unsigned count = 0;
    for (std::size_t b = 0; b < BENCHMARKS.size(); ++b) {
        if (BENCHMARKS[b].check_only) continue;
        ++count;
        out << "| " << BENCHMARKS[b].name << " |";
        for (std::size_t i = 0; i < runs.size(); ++i) {
            out << ' ' << cpi_cell(runs[i].results[b]) << " |";
            sums[i] += runs[i].results[b].metrics.cpi;
        }
        out << '\n';
    }
    out << "| **Average** |";
    for (double sum : sums) out << " **" << fixed(sum / count, 2) << "** |";
    out << "\n| **Speedup** |";
    for (double sum : sums) out << " **" << fixed(sums.front() / sum, 1) << "x** |";
    out << "\n\n## Check: given programs\n\n"
        << "CPI on the F1 lights (tb/f1/f1.S) and the reference pdf program (tb/reference/pdf.s),\n"
        << "with the speedup over the first column. Not part of the average above.\n\n";
    header(out, "Program");
    for (std::size_t b = 0; b < BENCHMARKS.size(); ++b) {
        if (!BENCHMARKS[b].check_only) continue;
        const double first = runs.front().results[b].metrics.cpi;
        out << "| " << BENCHMARKS[b].name << " |";
        for (const auto& run : runs)
            out << ' ' << cpi_cell(run.results[b]) << " ("
                << fixed(first / run.results[b].metrics.cpi, 1) << "x) |";
        out << '\n';
    }
    return out.str();
}

template <typename Model>
ModelRun run_all(const std::string& name, bool& all_ok) {
    ModelRun run{name, {}};
    for (const auto& bench : BENCHMARKS) {
        std::cout << "bench [" << name << "]: " << bench.name << "..." << std::flush;
        const auto result = ::run<Model>(bench);
        std::cout << ' ' << result.perf.cycles << " cycles, CPI " << fixed(result.metrics.cpi, 3)
                  << (result.status == "ok" ? "" : "  [" + result.status + "]") << '\n';
        all_ok &= result.status == "ok";
        run.results.push_back(result);
    }
    return run;
}

}  // namespace

int main(int argc, char** argv) {
    try {
        bool all_ok = true;
        std::vector<ModelRun> runs;
#define RUN_MODEL(Model, name) runs.push_back(run_all<Model>(name, all_ok));
        BENCH_MODELS(RUN_MODEL)
#undef RUN_MODEL

#if defined(BENCH_COMPARE)
        const auto text = comparison(runs);
#elif defined(BENCH_STEPS)
        const auto text = steps(runs);
#else
        const auto text = report(runs.front());
#endif
        std::cout << '\n' << text;
        if (argc > 1) {
            std::ofstream file(argv[1]);
            if (!file) throw std::runtime_error(std::string("cannot write ") + argv[1]);
            file << text;
            std::cout << "\nSaved to " << argv[1] << '\n';
        }
        return all_ok ? 0 : 1;
    } catch (const std::exception& e) {
        std::cerr << "bench_cpu: " << e.what() << '\n';
        return 1;
    }
}
