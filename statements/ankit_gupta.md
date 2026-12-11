# Personal statement by Ankit Gupta

I implemented instruction and data memory, load and store logic, and unit tests for those modules. I worked with Kobi on the register file. I split the CPU into five pipeline stages and wired them together in the top module. On `pipeline_cache`, I built the L1, L2 and L3 data cache, added a store queue and forwarding from pending stores to loads, and extended Kobi’s benchmark runner. [Cache branch](https://github.com/Uzu-Tech/RISC-V-Team7/tree/pipeline_cache)

## 1. Testing and verification

I ran the same programs with uncached RAM, L1, L1 + L2 and L1 + L2 + L3. The runner checks final registers and RAM against the uncached run and counts the cycles spent flushing dirty lines. My cache tests cover stores that cross a line boundary, dirty evictions and L2 hit timing. The cache branch passed 43 automated tests and all five course tests. [Benchmark runner](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/bench/bench_cpu.cpp) · [Hierarchy tests](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/verification/cache_hierarchy.cpp) · [Write back test](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/verification/writeback.cpp)

## 2. Data cache extension

- **First L1.** I built a 4 KiB cache with two ways per set, 16 bytes per line and least recently used replacement. I started with write through so I could check stores directly in RAM. On a miss, Memory held the request and stalled younger instructions while Write Back finished older work. [First L1 implementation](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2970ff0)
- **Store queue and forwarding.** With write through still in place, I first added a queue so stores could finish in the background. I then added forwarding so loads could read bytes from pending stores. The queue reduced how long the CPU waited, but every store still went to RAM.
- **Write back.** I then implemented write back to reduce RAM traffic. Multiple stores to the same line could share one write on eviction or flush. The cost was fetching the line on a store miss. [Store queue and write back](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2008f9c)
- **L2 and L3.** I reused one configurable module for the 16 KiB L2 and 64 KiB L3. L1 gave a 30.21× speedup over uncached RAM on bubble sort. The 8 KiB image was fastest with L1 and L2. Adding L3 roughly halved the cycles for the 32 KiB image compared with L1 and L2. [Cache implementation](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/rtl/line_cache.sv) · [Benchmark results](https://github.com/Uzu-Tech/RISC-V-Team7/blob/2008f9c/bench/results.md)

## 3. Memory and pipeline work

- **Memory.** I implemented the instruction and data memories, store byte selection, and sign or zero extension for loads. I tested both memories and the load and store logic. [Memory modules](https://github.com/Uzu-Tech/RISC-V-Team7/commit/700f8d4) · [Load and store logic](https://github.com/Uzu-Tech/RISC-V-Team7/commit/174bbaa) · [Unit tests](https://github.com/Uzu-Tech/RISC-V-Team7/commit/013cd8d)
- **Pipeline.** I implemented Fetch, Decode, Execute, Memory and Write Back as separate modules. I wired the whole CPU up in the top module using four pipeline registers to carry data and control signals between stages. [Pipeline refactor](https://github.com/Uzu-Tech/RISC-V-Team7/commit/11a03b7)

## What I learned and mistakes

### Testing and benchmarks

- **I benchmarked too early.** Testing one RAM read and write first would have caught the one-cycle write delay before it inflated my speedup results.

### Cache design and development

- **Seeing the whole CPU made debugging easier.** Early on, I focused on my own module. Once I understood how the stages passed data and control signals between them, it was easier to trace bugs and see how a change in one module would affect the rest of the CPU.
- **I grouped separately testable changes in one commit.** I built the store queue, forwarding and write back in stages, then committed them together. A reviewer had to trace queueing, load behaviour and the write policy through the same diff. Giving each working step its own commit and tests would have made it easier to review or revert a single change. [Combined commit](https://github.com/Uzu-Tech/RISC-V-Team7/commit/2008f9c)

## What I would do differently

1. **Talk through the whole design early.** I would ask each teammate to walk me through what they are building, even for modules I will never edit. Knowing how their parts fit together would help me make better decisions in my own code and debug problems across modules.
2. **Check the timing model first.** Time a single RAM read and write before comparing complete programs. That would have caught my one-cycle write mistake early.
3. **Commit each working step.** Give the store queue, forwarding and write back their own commits, each with the tests that show what changed.

4. **Test more cache designs.** If I had more time, I would try different line sizes and numbers of ways per set. I would also compare least recently used (LRU) with least frequently used (LFU), which evicts the line accessed fewest times. I would run the same benchmarks for each design and compare hit rates and total cycles.

## Use of AI

- **Learning cache concepts.** I used AI to understand cache replacement, write policies and store forwarding before implementing them.
- **Planning the work.** I used it to break designs into tasks and draft checklists of what each part should do. I put those checklists in code comments.
- **Writing and debugging code.** It helped with parts of the cache RTL, tests and benchmark code. I also used it to format SystemVerilog and C++ for readability.
- **Documentation and results.** It helped review my drafts and format benchmark results.

I made the system design decisions and chose what to change at each iteration. I made sure I understood every line of code, including the parts AI helped write.
