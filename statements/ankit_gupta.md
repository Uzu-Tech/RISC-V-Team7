# Personal statement by Ankit Gupta

My main contribution was the data memory path of our RV32I processor, from the load and store logic to the cache hierarchy on `pipeline_cache`.

## 1. Memory and pipeline integration

I implemented instruction and data memory, worked on the register file, and wrote unit tests for those modules. I also added the logic that selects the bytes for a store and extends a loaded byte or halfword to a 32 bit register value. [Memory and register file](https://github.com/Uzu-Tech/RISC-V-Team7/commit/700f8d4), [load and store logic](https://github.com/Uzu-Tech/RISC-V-Team7/commit/174bbaa), [unit tests](https://github.com/Uzu-Tech/RISC-V-Team7/commit/013cd8d).

I split the top level into pipeline stages and register modules. In the cache variant, the Memory stage holds the current instruction and stalls younger instructions while the cache completes a request. [Pipeline refactor](https://github.com/Uzu-Tech/RISC-V-Team7/commit/11a03b7), [cache integration](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2008f9c).

## 2. Designing the data cache

I started with a 4 KiB L1 with two ways per set, 16 bytes per line and least recently used replacement. I chose write through first because every store reached RAM, which made it easier to check that cached and uncached loads returned the same values. Once loads and stores worked through the cache, the main question became how much time the CPU still spent waiting for RAM. [Initial L1](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2970ff0).

### A timing mistake that changed my design

In my first benchmark, I made the mistake of charging only one cycle for a RAM write while charging 200 cycles for a read. That made me think the write through cache was giving a much bigger speedup than it was under the intended timing model. When I changed the write delay to 200 cycles, the cached run was much slower than I expected, and the measured speedup dropped.

I tried a store queue to let writes run in the background and forwarding to let loads use bytes from pending stores. Those changes hid some of the wait, but each store still generated a RAM write. With write back, repeated stores to the same line could share one write when the line was evicted or flushed. A store miss had a new cost because it fetched the line before updating it. [Store policies and tests](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2008f9c).

### Extending the cache to three levels

I used the same configurable module for the 16 KiB L2 and 64 KiB L3. I kept one CPU memory request in flight and made dirty evictions finish before fetching a replacement. That made it easier to trace where the latest copy of a line was. It also meant the CPU could have to wait for both a write and a refill on one miss. [Cache hierarchy](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/rtl/line_cache.sv).

## 3. Benchmarking and verification

I extended Kobi’s benchmark runner to run the same program with uncached RAM, L1 alone, L1 with L2, and all three levels. I chose programs where I could explain the result from the data they accessed. F1 made no data memory accesses in the benchmark, so I kept it as a CPU test. Bubble sort repeatedly reused a small array and ran *30.21× faster* with L1 than with uncached RAM. The 8 KiB image fit in L2 and was fastest with two cache levels. Adding L3 roughly halved the runtime of the 32 KiB image compared with L1 and L2. Seeing these results side by side helped me understand why L3 could slow down bubble sort and still be worth adding for the larger image. [Benchmark results](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/bench/results.md).

I added a final flush to the benchmark so the comparison includes the cost of writing dirty data to RAM. The runner checks the final registers and RAM against the uncached run. I also tested a store spanning two lines, a dirty line written all the way to RAM, and the timing of an L2 hit. The five tests supplied by the course passed on the default build of the cache branch. [Cache tests](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/verification/cache_hierarchy.cpp), [write back tests](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/verification/writeback.cpp).

## What I would do differently

I would check the cost of a single RAM read and write before running a whole program. That small test would have caught my timing mistake early.

I would spend more time trying different cache layouts to see how they affect performance across programs and use these results to decide what worked best.

With more time, I would try fetching the requested word first on a load miss. In my design, a load waits for all four words in the line, even when it only needs the first one. I would let the CPU use that word as soon as it arrives while the cache fills the rest of the line. I would run the same image benchmark and compare CPI. The hit rate could stay the same even if the CPU spent fewer cycles waiting.

I would also compare our least recently used policy with first in, first out. The first evicts the line that has gone the longest without an access. The second evicts the line that entered the set first, even if the CPU just used it. I would keep the cache size and line size fixed so I could see what difference that one decision made.

## My design decisions and use of AI

I made all the system level design choices for my work and decided what to change at each iteration. I used AI to help write parts of the implementation. Whether I wrote a line myself or used code written by AI, I made sure I understood what every line did and how it fitted into the design.
