# RTL

A 5-stage pipelined RV32I CPU (Fetch, Decode, Execute, Memory, Write Back) with branch
prediction, a data cache, exception handling, and post-quantum and geometric algebra
instructions. `top.sv` is the top module.

For each module, **Principal** names who did most of the work, and **Helped** names anyone who
contributed part of it.

## Coding style

- **Types end in `_t`.** This applies to every struct and enum, for example `decode_data_t`
  and `alu_ctrl_t`.
- **Inputs, then outputs.** A module's port list gives its inputs first, then a blank line,
  then its outputs.

## Pipeline

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `top.sv` | Connects the stages, pipeline registers, hazard unit and performance counters. | Ankit, Kobi | Ivan |
| `types.sv` | Shared package: memory map, instruction encodings, and the struct each stage passes on. | Kobi | Ivan, Pranav (extension fields) |
| `pipe_reg.sv` | One pipeline register for any stage struct, with stall and flush. | Kobi | |
| `fetch.sv` | PC register, instruction memory and branch predictor. | Ankit, Kobi | |
| `decode.sv` | Register file read, control unit and immediate. | Ankit, Kobi | |
| `execute.sv` | Forwarding, ALU, branch check and each extension's unit. Picks the result. | Ankit, Kobi | |
| `memory.sv` | Loads and stores through the data cache, or straight to data memory. | Ankit | Kobi |
| `hazard_unit.sv` | Load-use stalls, mispredict flushes, and holds while Memory or Execute is busy. | Kobi | |
| `forwarding_unit.sv` | Forwards results from Memory and Write Back to Execute. | Pranav, Ankit | Kobi |
| `perf_counter.sv` | Counts cycles, retired instructions, branches, mispredicts and stalls. | Kobi | |

## Core units

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `pcreg.sv` | Program counter register. | Ivan | |
| `instr_mem.sv` | Instruction memory (64 KiB from `0xBFC00000`). | Pranav | Ankit |
| `control_unit.sv` | Decodes an instruction into its control signals, and flags illegal ones. | Pranav | Kobi |
| `sign_extend.sv` | Builds the immediate for each instruction format. | Pranav | |
| `regfile.sv` | 32 registers; `a0` is also a top-level output. | Kobi | Ankit |
| `alu.sv` | Arithmetic, logic, shifts and comparisons. | Kobi | |
| `branch_unit.sv` | Resolves branches and jumps, and checks the prediction. | Kobi | |
| `data_mem.sv` | Byte-addressed data memory (128 KiB). | Ankit | |
| `load_store.sv` | Byte enables for stores, and sign or zero extension for loads. | Ankit | |

## Branch prediction

Chosen by name with `BP_TYPE` (`make ... BP=<name>`). See the root README for results.

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `branch_predictor.sv` | Picks the predictor and the predicted PC. | Kobi | |
| `branch_decoder.sv` | Finds branches, jumps, calls and returns in Fetch. | Kobi | |
| `bp_not_taken.sv` | Always predicts not taken. | Kobi | |
| `bp_btfn.sv` | Backward taken, forward not taken. | Kobi | |
| `bp_bimodal.sv` | A 2-bit counter per branch. | Kobi | |
| `bp_gshare.sv` | 2-bit counters chosen by the PC XOR global history. | Kobi | |
| `stack.sv` | Return address stack. | Kobi | |

## Data cache

The default build uses all three cache levels with write-back. Use `CACHE_LEVELS` to
choose the depth or set `WRITE_BACK=0` for a write-through L1.

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `data_cache.sv` | L1 data cache: 2-way, LRU, 16-byte lines. | Ankit | |
| `line_cache.sv` | L2 and L3 caches, passing whole lines. | Ankit | |
| `store_queue.sv` | Buffers stores to memory, with optional forwarding to loads. | Ankit | |
| `read_delay.sv` | Models memory that takes several cycles. | Ankit | |

## Exception handling

An illegal instruction is skipped and its cause (2) is recorded in `mcause`, which
`csrr rd, mcause` reads.

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `exception_unit.sv` | Skips an illegal instruction and records `mcause`. | Pranav | |

## Post-quantum extension

Hardware for ML-KEM: the full RV32M extension (multiply, divide and remainder), `modmulq`
(custom-0), and Keccak state instructions (custom-1).

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `multiply.sv` | RV32M multiplies, in one cycle. | Ivan | |
| `divide.sv` | RV32M divides and remainders: 32 cycles of shift and subtract, which hold the pipeline. | Ivan | |
| `modq.sv` | Montgomery multiplication modulo 3329. | Ivan | |
| `keccak.sv` | Keccak state, with a 24-cycle permutation that holds the pipeline. | Ivan | |
| `keccak_round.sv` | One Keccak-f[1600] round. | Ivan | |

## Geometric algebra and matrix extension

`gprod2` (funct3 0) and `matvec2` (funct3 1), R-type in custom-2 (opcode `0x5b`), funct7 0.

| Module | What it does | Principal | Helped |
|---|---|---|---|
| `gprod2.sv` | 2D geometric product of two packed 8-bit vectors: dot and wedge. | Pranav | |
| `matvec2.sv` | 2×2 matrix times a 2D vector, all 8-bit. | Ivan | |
| `bca_accumulator.sv` | Sums wedge products over a window. Not connected to the CPU. | Pranav | |
