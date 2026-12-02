#pragma once

#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <memory>
#include <optional>
#include <string>
#include <concepts>
#include <format>
#include <gtest/gtest.h>
#include <filesystem>

#include "verilated.h"
#include "verilated_fst_c.h"

constexpr int TRACE_LEVELS = 99;

namespace TestBench {
inline std::string default_trace_path() {
    const auto* info = ::testing::UnitTest::GetInstance()->current_test_info();
    if (!info) return {};
    std::string name = std::format("{}.{}", info->test_suite_name(), info->name());
    return std::format("{}/{}.fst", WAVES_DIR, name);
}

struct Config {
    std::optional<std::string> trace_path = std::nullopt;
    std::string program;
};

template <typename Module>
class Simulator {
public:
    // Each simulator has its own context, so plusargs (like +PROGRAM) are per simulator.
    explicit Simulator(const Config& config = {})
        : context_(std::make_unique<VerilatedContext>()) {

        // Change the module's plus args to get the specific program in instr mem
        if (!config.program.empty()) {
            const std::string arg = "+PROGRAM=" + config.program;
            const char* argv[] = {"", arg.c_str()};
            context_->commandArgs(2, argv);
        }

        context_->traceEverOn(true);
        top_ = std::make_unique<Module>(context_.get());
        top_->eval();

        const std::string path = config.trace_path.value_or(default_trace_path());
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

    void run(std::size_t cycles, std::invocable<size_t> auto&& check) {
        for (std::size_t i = 0; i < cycles && !context_->gotFinish(); ++i) {
            tick();
            check(i);
        }
    }

private:
    std::unique_ptr<VerilatedContext> context_;  // declared first: must outlive top_
    std::unique_ptr<Module> top_;
    std::unique_ptr<VerilatedFstC> trace_;
    std::size_t cycles_ = 0;
    std::uint64_t time_ = 0;
};

}  // namespace TestBench