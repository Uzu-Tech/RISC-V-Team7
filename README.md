# Branch prediction

This branch adds branch prediction to the 5-stage pipelined CPU. The predictor is chosen when the
CPU is built, and the default is `not_taken`. Fetch predicts the next PC every cycle, so a
correctly predicted branch costs no cycles. A wrong prediction is caught in Execute, which flushes
the two wrong-path instructions and redirects Fetch.

## Running it

```sh
make test BP=gshare                  # build and test the CPU with a chosen predictor
make f1 BP=gshare                    # BP= works with any make command
make bench-bp                        # compare every predictor, writes bench/bp_results.md
make bench-bp BPS="bimodal gshare"   # ... only these predictors
```

`BP` is one of `not_taken`, `btfn`, `bimodal` or `gshare`. `make verify` runs the given
`tb/doit.sh`, which always builds the default, `not_taken`.

## Predictors

| Predictor | How it predicts a branch |
|---|---|
| `not_taken` | Never taken. The baseline. |
| `btfn` | Taken if it jumps backwards (a loop), not taken if forwards. |
| `bimodal` | A 2-bit counter per branch, in a 256-entry table indexed by PC. |
| `gshare` | 256 2-bit counters indexed by PC XOR the last 8 branch outcomes. |

With every predictor:
- **JAL** always jumps: its target is known from the instruction.
- **Calls and returns** use a 16-entry return address stack. A call pushes its return address, and
  a return predicts the address on top.

## Results

Averages over the `bubble_sort`, `box_blur`, `branch_patterns` and `fibonacci` benchmarks. The
full tables are in [`bench/bp_results.md`](bench/bp_results.md).

| Metric | `not_taken` | `btfn` | `bimodal` | `gshare` |
|---|--:|--:|--:|--:|
| Branch accuracy (higher is better) | 51.3% | 73.0% | 81.1% | **90.5%** |
| Mispredicts per 1000 instructions | 76.51 | 49.41 | 33.64 | **13.25** |
| CPI lost to mispredicts | 0.153 | 0.099 | 0.067 | **0.027** |

The F1 and pdf programs are also run with each predictor, but only to check that they still give
the right result.

## Files

| File | Purpose |
|---|---|
| [`rtl/branch_predictor.sv`](rtl/branch_predictor.sv) | Chooses the predictor by name (`BP_TYPE`) and picks the predicted PC. |
| [`rtl/branch_decoder.sv`](rtl/branch_decoder.sv) | Finds branches, JALs, calls and returns in Fetch, and their targets. |
| [`rtl/bp_*.sv`](rtl/) | One file per predictor, all with the same ports. |
| [`rtl/stack.sv`](rtl/stack.sv) | The return address stack. |
| [`rtl/branch_unit.sv`](rtl/branch_unit.sv) | Checks the prediction in Execute and sends the outcome back to train the predictor. |
| [`bench/`](bench/) | The benchmark runner, its programs and results. |
