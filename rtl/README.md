# RTL: Single-Cycle RV32I CPU

`top.sv` is the top module. Its ports (`clk`, `rst`, `trigger`, `a0`) match the
interface `tb/doit.sh` requires.

## Modules and authors

<!-- TODO: The brief requires this table: who wrote which module/file. Use real names, not
     GitHub usernames, and keep it consistent with the personal statements and commit
     history. Credit pair work as e.g. "Name A, Name B (co-authored)". -->

| File | Purpose | Author(s) |
|---|---|---|
| `top.sv` | Connects every module into the single-cycle datapath; next-PC and writeback muxes | <!-- TODO --> |
| `types.sv` | Shared package: memory map, `instruction_t`, enums for ALU ops, immediates, PC source, result source, memory size | <!-- TODO --> |
| `pcreg.sv` | Program counter register; resets to `0xBFC00000` | <!-- TODO --> |
| `instr_mem.sv` | 4 KiB byte-addressed instruction ROM; loads `program.hex` (or `+PROGRAM=`) | <!-- TODO --> |
| `control_unit.sv` | Decodes opcode/funct3/funct7[5] into control signals | <!-- TODO --> |
| `sign_extend.sv` | Builds the I/S/B/U/J immediate | <!-- TODO --> |
| `regfile.sv` | 32 × 32-bit registers, x0 hard-wired to 0, exposes `a0` | <!-- TODO --> |
| `alu.sv` | ADD, SUB, shifts, comparisons and logic ops | <!-- TODO --> |
| `branch_unit.sv` | Compares rs1/rs2 for BEQ…BGEU and resolves `PC_BRANCH` | <!-- TODO --> |
| `load_store.sv` | Byte enables for stores; size and sign extension for loads | <!-- TODO --> |
| `data_mem.sv` | 128 KiB byte-addressed data RAM; loads `data.hex` (or `+DATA=`) at `0x10000` | <!-- TODO --> |

## Notes

<!-- TODO (optional): Anything a reader of the RTL needs that the main README doesn't cover,
     e.g. naming conventions, why memories are byte arrays, lint rules (verilator -Wall clean). -->
