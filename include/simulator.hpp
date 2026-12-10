#pragma once

#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <memory>
#include <string>
#include <vector>
#include <filesystem>

#include "verilated.h"
#include "verilated_fst_c.h"

// Clocked Verilator simulation of any module, with optional FST waveform.
// No GoogleTest dependency, so the testbenches and the Vbuddy runner share it.

constexpr int TRACE_LEVELS = 99;

namespace TestBench {

struct Config {
    std::string program;     // +PROGRAM= hex file for instr_mem (empty: program.hex)
    std::string data;        // +DATA= file loaded into data_mem at 0x10000 (empty: data.hex)
    std::string trace_path;  // FST waveform to write (empty: no waveform)
};

template <typename Module>
class Simulator {
public:
    // Each simulator has its own context, so plusargs (like +PROGRAM) are per simulator.
    explicit Simulator(const Config& config = {})
        : context_(std::make_unique<VerilatedContext>()) {

        std::vector<std::string> args = {"sim"};
        if (!config.program.empty()) args.push_back("+PROGRAM=" + config.program);
        if (!config.data.empty()) args.push_back("+DATA=" + config.data);
        std::vector<const char*> argv;
        for (const auto& arg : args) argv.push_back(arg.c_str());
        context_->commandArgs(static_cast<int>(argv.size()), argv.data());

        context_->traceEverOn(true);
        top_ = std::make_unique<Module>(context_.get());
        top_->eval();

        const std::string& path = config.trace_path;
        if (!path.empty()) {
            std::filesystem::create_directories(std::filesystem::path(path).parent_path());
            trace_ = std::make_unique<VerilatedFstC>();
            top_->trace(trace_.get(), TRACE_LEVELS);
            trace_->open(path.c_str());
            trace_->dump(time_++);
        }
    }

    ~Simulator() {
        top_->final();
        if (trace_) trace_->close();
    }

    Simulator(const Simulator&) = delete;
    Simulator& operator=(const Simulator&) = delete;

    const Module& get() { return *top_.get(); }
    std::size_t cycles() const { return cycles_; }
    Module* operator->() { return top_.get(); }
    // Evaluates and records a trace sample, so combinational tests produce waveforms too.
    void eval() {
        top_->eval();
        if (trace_) trace_->dump(time_++);
    }

    // One rising edge is one CPU cycle. Observe outputs after tick() returns.
    void tick() {
        top_->clk = 0;
        eval();
        top_->clk = 1;
        eval();
        cycles_++;
    }

private:
    std::unique_ptr<VerilatedContext> context_;  // declared first: must outlive top_
    std::unique_ptr<Module> top_;
    std::unique_ptr<VerilatedFstC> trace_;
    std::size_t cycles_ = 0;
    std::uint64_t time_ = 0;
};

}  // namespace TestBench
