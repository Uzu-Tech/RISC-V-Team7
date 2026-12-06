#pragma once

// Shared by every testbench in verification/tests/<module>/.

#include <string>

#include "gtest/gtest.h"

// build/waves/<module>/<Suite>.<Test>.fst for the running test, for TestBench::Config::trace_path:
//   TestBench::Simulator<Vdut> sim{{.trace_path = current_test_trace_path()}};
inline std::string current_test_trace_path() {
    const auto* info = ::testing::UnitTest::GetInstance()->current_test_info();
    if (!info) return {};
    return std::string(WAVES_DIR "/") + info->test_suite_name() + "." + info->name() + ".fst";
}
