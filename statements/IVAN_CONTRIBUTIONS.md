# Ivan’s personal contribution to RISC-V Team 7

## Contributions

My main focus was speeding up ML-KEM-512 on our pipelined CPU. Across my staged runs, a full key exchange went from 9,299,418 simulated cycles on RV32I to 1,334,237 with modular multiplication, Keccak and standard multiplication in hardware. [Benchmark results](#ml-kem-512-benchmark-results)

My first Keccak interface made the CPU read back the full 200-byte state after each permutation. That took 50 reads. When I followed the SHA3-256 call in C, I saw it only needed 32 bytes for its result. I changed the output routine so that call reads just eight words. Next time I design an accelerator, I’d trace one complete call first and work out exactly what the program needs back. [Using Keccak from C](#using-keccak-from-c)

| Contribution | What I did | Commits |
| --- | --- | --- |
| Post-quantum hardware | I built a Keccak unit that reuses one round of logic for all 24 rounds, and a `MODMULQ` instruction for polynomial products modulo 3329. My pipeline tests checked that a skipped Keccak instruction leaves the state intact and a full permutation retires once. | [Accelerators and pipeline tests · 9fd1038](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9fd1038130c538d895d6a72953db8e7148c04f83) |
| ML-KEM software and build | I adapted PQClean’s C implementation to use the new instructions. My program generates a key pair, encapsulates and decapsulates a secret, then compares all 32 bytes. AI wrote the CMake targets I used to benchmark the accelerators in stages. | [Exchange program · 9fd1038](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9fd1038130c538d895d6a72953db8e7148c04f83#diff-4e8a625fd1bb596cd82a8ff5994ae92b7d8b4171a5f14574ba1e6bd617d355fb) · [Build targets · 1b70e4a](https://github.com/Uzu-Tech/RISC-V-Team7/commit/1b70e4a30d411ef3c278b220aa8336d22fc83fd0) |
| RV32M arithmetic | I used one multiplier for signed and unsigned products. For division and remainder, I reused one subtractor over 32 steps and handled a zero divisor separately. | [Multiplier · 9fd1038](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9fd1038130c538d895d6a72953db8e7148c04f83#diff-15596f5fcaf1ef6bfb35299e2005aad4ef83009fa73e9a59032694f8b2df99f0) · [Divider · 9fadca2](https://github.com/Uzu-Tech/RISC-V-Team7/commit/9fadca2293df7bb518e76e9c8325097facf311d8) |
| Single-cycle CPU | I wrote the program counter and connected the team’s control unit, ALU, registers and memories in `top.sv`. I wired the branch and jump targets and selected which result each instruction writes back to a register. | [Program counter · fcb22b3](https://github.com/Uzu-Tech/RISC-V-Team7/commit/fcb22b38e1f593d64774648e74b0b52ac1170222) · [Initial top · 73f9f7e](https://github.com/Uzu-Tech/RISC-V-Team7/commit/73f9f7e287409c12783ba81f33c3cb3b76da236b) · [Integrated datapath · cf68828](https://github.com/Uzu-Tech/RISC-V-Team7/commit/cf688282b01fbf7227fd6033bca25eb33f01289d) |
| CPU verification | I wrote seven whole-CPU tests. They checked loads and stores, branches and jump return addresses, the F1 sequence and reset, and whether nested C calls returned the right sum and restored the stack pointer. | [Test programs and assertions · 99bf4ce](https://github.com/Uzu-Tech/RISC-V-Team7/commit/99bf4ceb6b475785ebb4fa2a8e98fd21b219ac6b) |
| F1 starting lights and Vbuddy | I wrote the F1 assembly, ran it on the physical Vbuddy, and added timing output so I could check each light change. Kobi wrote the C++ wrapper I used to drive the board. | [F1 assembly · b2366cd](https://github.com/Uzu-Tech/RISC-V-Team7/commit/b2366cd7520e9b33eabe40044ec6f96840c4eab2) · [Vbuddy timing · 09f0151](https://github.com/Uzu-Tech/RISC-V-Team7/commit/09f0151077c1c2d6a4c14fd77965e615d53a1ebe) |
| Matrix extension | I designed `MATVEC2` to multiply a packed 2×2 matrix by a vector. I led the simulated cycle-count comparison with Pranav’s `GPROD2`, with help from Pranav. | [Matrix RTL](../rtl/matvec2.sv) · [Single-cycle wiring · 437259a](https://github.com/Uzu-Tech/RISC-V-Team7/blob/437259a776e3ffc8d585aa3740cb06c7ee2a970e/rtl/top.sv) |

## Post-quantum extension

I developed the accelerator hardware, the ML-KEM exchange program and the whole-CPU tests on my `post-quantum-extension` branch. [Browse the branch](https://github.com/Uzu-Tech/RISC-V-Team7/tree/post-quantum-extension) · [Exchange program](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9fadca2293df7bb518e76e9c8325097facf311d8/verification/pqc/mlkem/main.c#L47-L57) · [Pipeline tests](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9fadca2293df7bb518e76e9c8325097facf311d8/verification/tests/top/pipeline.cpp#L99-L193)

Reading about companies moving to post-quantum key exchange made me curious about how many cycles our 32-bit CPU would need to establish one shared secret. I chose ML-KEM-512 because I could run the whole exchange in simulation and measure the effect of each hardware change.

### Choosing what to accelerate

I used AI to help me understand PQClean’s C implementation of ML-KEM-512. I focused on where the code repeatedly uses the Keccak permutation and modular multiplication.

**Hashing.** In `fips202.c`, SHA3-256 and SHAKE128 both call `keccak_squeezeblocks`. Inside its software loop, `KeccakF1600_StatePermute(s)` runs once per output block. That gave me one hardware target shared by both functions.

```c
// SHA3-256 produces a fixed-size digest.
keccak_squeezeblocks(t, 1, s, SHA3_256_RATE);
// SHAKE128 can produce several blocks.
keccak_squeezeblocks(output, nblocks, state->ctx, SHAKE128_RATE);
```

**Arithmetic.** I followed the matrix-vector product in `indcpa.c` down to polynomial multiplication in `ntt.c`. The inner loop of the number-theoretic transform (NTT) uses the same multiply-and-reduce operation.

```c
// One multiply in the forward NTT.
t = fqmul(zeta, r[j + len]);
// Software implementation inside fqmul.
return PQCLEAN_MLKEM512_CLEAN_montgomery_reduce((int32_t)a * b);
```

I also found ordinary integer products in coefficient reduction and ciphertext compression. Those gave me a separate use for a standard multiplier.

### Software baseline and staged implementation

Once I’d identified those targets, I compiled ML-KEM using the base RISC-V instructions (RV32I) and ran it in Verilator on our team’s pipelined CPU design. In `main.c`, these three calls perform key generation, encapsulation and decapsulation.

```c
publish_public_key();
send_locked_secret();
open_locked_secret();
```

I enabled one change at a time and reran the same program. I kept the input seed and halt point fixed, compared all 32 bytes of the sender’s and receiver’s secrets, and counted cycles from reset to halt.

Seeing all 32 bytes match told me the sender and receiver agreed. Once I enabled my Keccak unit, both sides used it, so a mistake in the unit could still give them the same wrong answer. Next time I’d use an independent ML-KEM test case with a known ciphertext and shared secret. I’d compare both after each hardware change so I could see exactly when a result first went wrong.

| Change I enabled | Relevant code |
| --- | --- |
| 1. Use `MODMULQ` in polynomial products. My unit multiplies the coefficients, subtracts a multiple of 3329 to clear the low 16 bits, then shifts right by 16. | `r[0] = basemul_fqmul(a[1], b[1]);` in `ntt.c` |
| 2. Reuse the same unit in the forward and inverse NTT. Changing their shared `fqmul` helper let me measure the benefit of a second use without adding hardware. | `return modmulq(a, b);` in the `PQC_MODQ_NTT` path of `ntt.c` |
| 3. Run the Keccak permutation in hardware for SHA-3 and SHAKE. The controller saves each round’s output as the next round’s input. | `state <= next_state;` in `keccak.sv` |
| 4. Enable my RV32M multiplier for ordinary products in reduction and compression. A 33rd bit on each operand selects signed or unsigned multiplication. | `t *= KYBER_Q;` in the Barrett reduction in `reduce.c` |

I also implemented RV32M division and remainder separately, reusing one subtractor over 32 clocks.

### Implementing Keccak

I used AI to brainstorm ways to lay out the Keccak state in hardware. I pictured it as a 5×5 grid where each cell, called a *lane*, holds 64 bits. I wrote `keccak_round.sv` to do the five steps below in one clock cycle. The controller in `keccak.sv` saves the result and feeds it back for the next round, so all 24 rounds share the same hardware. One `KROUND` executes Theta through Iota together. [Keccak tests](#keccak-tests)

**Theta mixes columns.** I XOR the five lanes in each column to get its parity. I combine the left column’s parity with the right column’s parity rotated by one bit. All five lanes in the current column use that same mask.

```systemverilog
assign column_mask[x] = column_summary[LEFT_COLUMN]
                      ^ rotate_left(column_summary[RIGHT_COLUMN], 1);
assign theta_lane = state[LANE_INDEX] ^ column_mask[x];
```

**Rho rotates bits within a lane.** Each lane has a fixed rotation. In lane `(1,0)` the bits move left by one place, and the top bit wraps around to the bottom.

```systemverilog
assign rotated_lane = rotate_left(theta_lane, ROTATION_OFFSETS[LANE_INDEX]);
```

**Pi moves the whole lane.** The bits from `(1,0)` now go to column 0, row 2. Following this lane helped me check the rotation and destination separately. It would be easy to overlook a swapped row and column if I only traced `(0,0)`, which stays in place.

```systemverilog
localparam int DEST_COLUMN = y;
localparam int DEST_ROW = (2 * x + 3 * y) % 5;
assign moved[DEST_COLUMN][DEST_ROW] = rotated_lane;
```

**Chi mixes neighbours in a row.** For each bit, I look at the same position in the next two lanes. If their bits are 0 and 1 respectively, I flip the current bit.

```systemverilog
assign flip_mask = ~moved[RIGHT_COLUMN][y] & moved[SECOND_RIGHT_COLUMN][y];
assign mixed[LANE_INDEX] = moved[x][y] ^ flip_mask;
```

I kept Pi’s output in `moved` and wrote Chi’s results to `mixed`. Updating a row in place could make a later lane read a bit I’d already flipped. Using two arrays let me check that every lane reads the row exactly as Pi left it.

**Iota applies the round constant.** I copy Chi’s result, then XOR this round’s constant into lane zero. The controller saves that state on the next clock edge.

```systemverilog
always_comb begin
    next_state = mixed;
    next_state[0] = mixed[0] ^ ROUND_CONSTANTS[round_index];
end
```

I checked all 25 lanes against published values after the 24th round. A mismatch that late is hard to trace. Next time I’d use my `KROUND` instruction to compare the state after each round so I could start debugging at the first difference.

### Using Keccak from C

ML-KEM uses SHA3-256 to turn a variable-length input into a 32-byte hash. My first interface needed 50 writes to load the state and 24 commands to run the rounds. I added `KXOR` to mix input directly into the state and `KPERM` to run all 24 rounds with one instruction. [Hardware interface](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9fd1038130c538d895d6a72953db8e7148c04f83/verification/pqc/mlkem/keccak_hw.h)

```c
keccak_hw_absorb(input, inlen, SHA3_256_RATE, 0x06);
keccak_hw_squeeze(output, 32, SHA3_256_RATE);
```

The CPU reads each 64-bit lane in two halves. To catch a swap, my test starts with an all-zero state, runs the permutation and checks that the first read returns the low half of lane zero (`0x40e1dde7`). [CPU test](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9fd1038130c538d895d6a72953db8e7148c04f83/verification/tests/top/pipeline.cpp#L176-L193)

SHA3-256 processes 136-byte blocks. My C code adds padding to mark the end of the input. A 135-byte message leaves one byte for that padding. A 136-byte message fills the block, so the padding needs a new one. I’d check both cases by comparing all 32 output bytes with an independent software implementation.

`KPERM` holds Execute for 23 rounds and retires on the last. I gated state changes with the pipeline’s valid bit so a Keccak instruction skipped by a taken branch leaves the state untouched.

### How I tested the extension

I wrote unit tests to check each new module before running it in the whole CPU. For multiplication, I checked signed and unsigned operands and compared modular products against PQClean’s C routine. For division, I checked overflow, division by zero and a new request arriving while the divider was busy. For Keccak, I checked the lane values and reset the unit partway through a permutation to see whether it restarted at round zero.

#### Keccak tests

My three whole-CPU tests on `post-quantum-extension` checked how the Keccak unit worked with the pipeline. [Pipeline test source](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9fadca2293df7bb518e76e9c8325097facf311d8/verification/tests/top/pipeline.cpp#L143-L193)

- A load feeds a Keccak write with one stall. The following add sees the value read back from the unit.
- A taken branch skips a Keccak round and write. Reading the state confirms that both skipped instructions left it intact.
- A load feeds `KXOR`, then `KCLEAR` and `KPERM` produce the expected word. I check one load-use stall and nine retired instructions to catch a permutation counted twice.

I also ran six standalone checks on the Keccak unit. [Standalone Keccak tests](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9223b71a032af328ca1a9a2ad71aa269cab03f5e/verification/tests/keccak/keccak.cpp)

- **Theta, Rho, Pi, Chi and Iota.** Starting from zero, issue 24 individual `KROUND` commands and compare all 25 final lanes with the published vector.
- **Lane reads and writes.** Load both 32-bit halves of every lane, read them back in order, then permute that state and compare the result with the second vector.
- **Invalid commands and indices.** Check that an out-of-range word address cannot alias word 49 and that an invalid round leaves the state intact.
- **Full permutation.** Check that `KPERM` asserts the stall signal for the first 23 rounds and releases it on the 24th. Compare all 25 output lanes.
- **Reset during a permutation.** Reset after seven rounds, check all lanes are zero, then run 24 rounds and compare with the zero-state vector.
- **Absorb and clear.** Check that `KXOR` changes word 49 from `0xf0` to `0x0f`, an invalid `KCLEAR` preserves it, and a valid clear zeroes the state.

#### Integration problems I found

| Problem I had to solve | What I changed | How I checked it |
| --- | --- | --- |
| The original decoder looked at only one bit of the `funct7` field, so it could treat `MUL` as `ADD`. | I passed all seven bits to the decoder so it could select the multiplier. | My CPU test checked that multiplying 6 by 7 gave 42 and that an unsupported encoding left its destination register alone. |
| The simulator loaded the program automatically, but ML-KEM also needed a separate file containing its constant tables and initial data. | I changed the runner to load the matching data image alongside the instructions. | I used a small Fibonacci program that reads its starting values from data memory. It returned 4,181 and finished with its stack pointer at `0x20000`. |

### ML-KEM-512 benchmark results

Each row is a run of the full ML-KEM exchange on our simulated CPU. I changed which instructions the program used and read the cycle count from the CPU’s performance counter. The version that used all three hardware units took **85.7% fewer cycles** than the software baseline. [Original RV32I benchmark](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9223b71a032af328ca1a9a2ad71aa269cab03f5e/bench/mlkem_results.md) · [Separate RV32IM run](https://github.com/Uzu-Tech/RISC-V-Team7/blob/9223b71a032af328ca1a9a2ad71aa269cab03f5e/bench/mlkem_rv32im_results.md)

| Full-exchange build | Simulated cycles | Cycles saved vs previous build | Speedup vs RV32I |
| --- | ---: | ---: | ---: |
| RV32I software baseline | 9,299,418 | — | 1.00× |
| Add `MODMULQ` for polynomial products | 6,976,182 | 2,323,236 (25.0%) | 1.33× |
| Also use `MODMULQ` in both NTTs | 3,687,748 | 3,288,434 (47.1%) | 2.52× |
| Add hardware Keccak | 1,715,933 | 1,971,815 (53.5%) | 5.42× |
| Add standard hardware multiplication | **1,334,237** | 381,696 (22.2%) | **6.97×** |

### What I learned from the ML-KEM runs

I benchmarked two builds of the program on our pipelined CPU design. The first (RV32I) did ordinary multiplication in software. When I made it use my `MODMULQ` instruction for the polynomial products and transforms, the whole exchange took 60.3% fewer cycles. The second build (RV32IM) already used our CPU’s multiply instruction. Using `MODMULQ` in the same places then saved 13.2%. That helped me understand the first result. Part of the gain came from giving the program a faster way to multiply in the first place.

I could also see the effect of my Keccak unit in the second build. With `MODMULQ` already in use, the exchange took 3.28 million cycles. When I changed the program to use Keccak as well, it took 1.31 million. In that run, the CPU sent the full state to the Keccak unit and issued one instruction per round. Moving the rounds into hardware meant the CPU executed about 1.9 million fewer instructions, so the exchange finished in fewer cycles even though the average instruction took slightly longer.

My next simulation would use Keccak with `MODMULQ` switched off, so I could measure how much Keccak saves on its own in a full exchange. On an FPGA, I’d also like to compare the unit I built, which does one round per cycle, with a version that does two. Two rounds per cycle would finish in 12 cycles, but the second round has to wait for the first. If that doubles the length of each cycle, the 24 rounds still take the same time. I’d time the full exchange on the board and measure how much logic and energy each version uses.

## Other contributions

**Matrix extension.** I wrote `MATVEC2` to multiply a 2×2 matrix by a vector. I led the benchmark comparing it with `GPROD2` on the single-cycle CPU, with help from Pranav. Both instructions produced the expected dot and wedge products for all eight test pairs. With prepacked operands, both loops took 7 simulated cycles per pair. Starting with two packed vectors, `GPROD2` still took 7 cycles per pair and `MATVEC2` took 14 because its loop had to pack the matrix.

**Single-cycle CPU.** I wrote the program counter and wired the complete single-cycle datapath in `top.sv`. For a `jal`, I connected the PC plus the immediate to the next-PC input and routed PC + 4 back to the destination register so the subroutine could return. Kobi later integrated the pipelined top module. Before I wrote the tests for the single-cycle top module, I used AI to think through which paths I might miss. The seven integration tests I wrote exercised all three ways to select the next instruction address and all five sources for register writeback. [My single-cycle wiring](https://github.com/Uzu-Tech/RISC-V-Team7/blob/cf688282b01fbf7227fd6033bca25eb33f01289d/rtl/top.sv) · [Kobi’s pipelined integration](https://github.com/Uzu-Tech/RISC-V-Team7/commit/8323ccd89c0f1ecad9eb3fac413420f09ff5e76a)

| Assembly file | What I checked on the CPU |
| --- | --- |
| `store_load_use.S` | A store wrote 42, a load read it back and the next add produced 43. I also checked signed loads and partial stores. |
| `branch_skips_store.S` | All six conditional branches chose the right stores, including when the same byte compared differently as signed and unsigned. |
| `delta_encode.S` | Shifts, arithmetic and memory worked together to flag differences of −129 and 128, just outside the signed-byte range. |
| `jump_writeback.S` | Direct and indirect jumps saved the right return address. An indirect jump with an odd target cleared the low bit. |
| `f1.S` | Two tests checked every light pattern in a full sequence and that a mid-sequence reset restarted it with the lights off. |

The seventh test ran a compiled C program, `nested_calls_array.c`, and checked that nested calls returned the sum (20) and restored the stack pointer.

**F1 starting lights.** I used `jal` and `ret` to share one delay routine between the regular light steps and the pseudo-random hold before all eight lights go out. I could see the lights come on in order on the Vbuddy. To check the one-second gap, I logged both the CPU cycles and the elapsed time between changes. A regular step took 830 cycles in an early run and about 1,632 on the final pipelined CPU. I set the simulated clock to 1,632 Hz and checked that the lights changed about a second apart. Next time I’d measure one step on the CPU build I’m going to demonstrate before choosing the clock rate. [F1 assembly](../tb/f1/f1.S)

## AI use

- AI helped me understand PQClean’s C code.
- AI wrote the PQC linker script, startup assembly and CMake code for the ML-KEM builds.
- I used AI to brainstorm the Keccak layout and plan coverage before writing my top-module tests.
- I led the vector-product benchmark with help from Pranav. I compared `GPROD2` and `MATVEC2` with
  prepacked operands and with two packed vectors to measure the cost of building the matrix.
  I used AI to help write the assembly loops in `vector_products.S` and the C++ test harness in
  `vector_products.cpp`, which checks the results and counts simulated cycles.
- AI helped me format my statement and check it covered what the brief asked for.
