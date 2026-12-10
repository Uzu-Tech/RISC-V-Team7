# RV32I data cache

This branch adds three optional data cache levels to the pipelined CPU. Loads and stores check L1 (4 KiB) first. A miss goes to the next enabled level, through L2 (16 KiB) and L3 (64 KiB) to RAM. Instruction fetch uses separate memory.

Each set holds two 16 byte lines. On a store miss, the cache fetches the line before changing it. Repeated stores can update the same line in place. The cache writes the modified line to the next level when it evicts or flushes it.

## Run the tests and benchmarks

```sh
make deps    # Install build tools on first use
make check   # Run the team and course tests
make bench   # Compare uncached RAM, L1, L1 + L2 and L1 + L2 + L3
```

The benchmark flushes dirty lines to RAM and checks the final registers and memory against the uncached run. It writes cycle counts, cycles per instruction (CPI) and hit rates to `build/cache-results.md`.

## Benchmark results

Speedups are relative to uncached RAM and include the final flush. L1, L2 and L3 lookups take 4, 12 and 36 simulated cycles respectively. A RAM read or write takes 200 cycles per 32 bit word.

| Program | L1 | L1 + L2 | L1 + L2 + L3 |
| --- | ---: | ---: | ---: |
| Bubble sort | 30.21× | 30.01× | 29.30× |
| Image statistics 8 KiB | 3.39× | 7.25× | 7.02× |
| Image statistics 32 KiB | 3.39× | 3.35× | 6.71× |
| Pixel histogram | 6.28× | 6.19× | 5.92× |
| Reference PDF Gaussian | 8.38× | 8.33× | 8.04× |

Bubble sort’s 64 integers fit in L1. The image programs read the same pixels several times. The 8 KiB image fits in L2, while the 32 KiB image benefits most from L3.

[Cache implementation](rtl/line_cache.sv) · [Benchmark runner](bench/bench_cpu.cpp) · [Team README](https://github.com/Uzu-Tech/RISC-V-Team7/blob/main/README.md)
