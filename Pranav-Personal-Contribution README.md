# Individual Technical Contributions - Pranav Sharma | RISC-V Team 7

I took responsibillity for the core section of the control unit, ALU and sign extension. Having built this in Lab 4 for reduced (2 instructions) I first implemented them for RISC V Instruction Set and then took on the further stretch goal of supporting all RV32I instructions.
I also further contributed to the forwarding unit in hazard handling as well as exception handling as an extension feature.

On top of this I created my own extension unit evaluating a novel approach to financial analysis, comparing computations of geometric algebra to linear algebra for multivariate financial time-series analysis.

I first built the instruction-control and immediate-generation side of the small CPU in Lab 4, then created `control-alu-extension` from the team's `main` branch and developed it into a much wider execution and control system. That became the basis of the further stretch goal to support 37 ordinary RV32I instructions. 

Once the instruction set was working, I moved to pipeline forwarding, the custom geometric algebra extension and exception detection.

The below follows the order of implementation. I have catgeorised each section into my responsibillities, approach, implementation, testing and challenges faced, and an extra AI assistance declaration where appropriate.  

## Contents

1. [RV32I instructions](#1rv32i-instructions)
2. [Pipeline forwarding and data hazards](#2-pipeline-forwarding-and-data-hazard-handling)
3. [Exception detection](#3-exception-detection-)
4. [Geometric algebra extension: GPROD2](#4-geometric-algebra-extension--gprod2)
5. [References](#5-research-references)

---
# 1.RV32I instructions

## Stage 1: The starting point: Lab 4's reduced CPU

In Lab 4, we were asked to construct a **single-cycle processor that could run a counter program using `ADDI` and `BNE`**. 
I took the control-unit, sign-extension and instruction-memory side of that reduced design. My first decoder only needed to recognise two cases: `ADDI` writes an ALU result into a register, while `BNE` compares two registers and changes the next PC if they differ. The immediate generator had to interpret an ordinary I-type immediate for `ADDI` and rearrange the scattered B-type bits for a branch offset. In other words, even two instructions required the decoder, immediate generator, ALU inputs and PC selection to agree.

This is the code snipper for `ADDI`/`BNE` decode from the minimal Lab 4 implementation, before the full instruction-set extension:

```systemverilog
            7'b0010011: begin // I-type - OP-IMM family: register–immediate ALU instructions
                if (funct3 == 3'b000) begin 
                    //ADDI
                    reg_write = 1'b1; 
                    alu_src = 1'b1; 
                end
            end

            7'b1100011: begin // B-type - Branch instructions - branch if not equal (BNE)
                if (funct3 == 3'b001) begin 
                  
                    imm_src = 2'b01;
                    pc_src = ~eq; 
                    alu_ctrl = 4'b0001; // set ALU control to perform subtraction for comparison - CHECK IF SUB is 0 or 1 or 2 or 3!!!
                end
            end
```

## Stage 2: Building `control-alu-extension` from the reduced design

I created `control-alu-extension` from `main` to take the CPU beyond that two-instruction starting point. I expanded the control decoder alongside `alu.sv` and `sign_extend.sv`, because adding an instruction to only one of those modules would not make it executable.

I started with the arithmetic families. R-type instructions use two register operands; I-type arithmetic replaces the second register with a sign-extended immediate. The decoder needed to distinguish these, select the correct ALU operation, and enable register writeback. I extended support for arithmetic and bitwise operations, left and right shifts, and signed and unsigned comparisons. The distinction between `SLT` and `SLTU`, or `SRL` and `SRA`, matters for negative operands; `funct7` bit 5 distinguishes `ADD` from `SUB` and the right-shift variants where appropriate. The ALU also needs only the **low five bits** of the shift operand for RV32I.

I then expanded the instruction formats and control flow. That involved adding the S-type store immediate, broadening branch decoding beyond `BNE`, and making the branch condition use the correct signed or unsigned comparison result. 
Memory operations introduced separate questions of address calculation, access size, whether the loaded value should be sign-extended, and whether the instruction was permitted to write a register. 
The byte/halfword memory datapath itself was developed by my teammate Ankit; which I integrated into my control logic and execution.

The key design decision was to keep the modules consistent. `control_unit.sv` selects **what** to do, `sign_extend.sv` builds the correctly sized operand or branch offset, and `alu.sv` performs the selected calculation. If any one of those disagrees with the instruction encoding, the result can look plausible while still being wrong.

[Initial Control-ALU-Extension Commit](https://github.com/Uzu-Tech/RISC-V-Team7/commit/662dba80e4d67275b76e0c1001d11d985ab03e16) 
[ALU and Shift Work](https://github.com/Uzu-Tech/RISC-V-Team7/commit/d310be007a4bb7ef9db251c59fe6926ee43ce9c1)

## Stage 3: Further Stretch goal to 37 RV32I instructions

Once the arithmetic and basic control logic were in place, I continued the extension towards the **37 ordinary computational and control-flow RV32I instructions**. 

The final set covered ten register arithmetic operations, nine immediate arithmetic operations, five loads, three stores, six conditional branches and four upper-immediate/jump instructions.

| Instruction family | Instructions | Count |
| --- | --- | ---: |
| Register arithmetic and logic | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND` | 10 |
| Immediate arithmetic and logic | `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI` | 9 |
| Loads | `LB`, `LH`, `LW`, `LBU`, `LHU` | 5 |
| Stores | `SB`, `SH`, `SW` | 3 |
| Conditional branches | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU` | 6 |
| Upper immediates and jumps | `LUI`, `AUIPC`, `JAL`, `JALR` | 4 |
| **Total** | | **37** |

RV32I includes three further base instructions, `FENCE`, `ECALL` and `EBREAK`, so this is the **37-instruction stretch-goal subset**, My responsibility was principally the ALU, control logic, immediate generation and upper-immediate/jump extensions; teammates developed the memory datapath, dedicated branch-unit integration and other CPU components.

## Stage 4: Completing upper immediates and jumps

The final four instructions on this path were particularly useful for showing why decoding alone was insufficient. I extended the logic for `LUI`, `AUIPC`, `JAL` and `JALR` on `rv32i-jump-extension`. `JAL` and `JALR` must write `PC + 4` to the link register **while independently changing the next PC**. `JALR` must also clear bit zero of its computed destination. `AUIPC` writes `PC + immediate` without jumping, and `LUI` writes the immediate itself. That required new immediate formats, PC selection and result-source control to work together.

[Jump and upper-immediate work](https://github.com/Uzu-Tech/RISC-V-Team7/commit/76bb21cd6e8ef1e153aa25828c5a1f334d570527) · 

## How the execution and control path fits together

The instruction comes in as a 32-bit value, but the CPU needs several different control decisions from it. The decoder reads the opcode and function bits; the immediate generator builds the correct I/S/B/U/J value; the ALU consumes either two registers or one register and an immediate; and the PC/writeback selectors determine where execution goes and what result gets saved. Supporting the 37 instructions meant extending these paths together, not just adding cases to a `case` statement.

```mermaid
flowchart LR
    INS["32-bit instruction"] --> DEC["control_unit.sv: decode"]
    INS --> IMM["sign_extend.sv: I/S/B/U/J immediates"]
    REGS["Register operands: rs1, rs2"] --> OPMUX["ALU operand selection"]
    IMM --> OPMUX
    DEC -- "alu_src + alu_ctrl" --> OPMUX
    OPMUX --> ALU["alu.sv: execute"]
    DEC -- "pc_src" --> PC["Next-PC selector"]
    IMM --> PC
    ALU --> PC
    DEC -- "mem_write + mem_size" --> DMEM["Data memory"]
    ALU --> DMEM
    DEC -- "result_src + reg_write" --> WB["Writeback selector"]
    IMM --> WB
    ALU --> WB
    DMEM --> WB
```

*This is the execution/control relationship for the extended CPU. The PC, register-file and memory datapaths were integrated at team level.*

## The SystemVerilog implementation

The code snippets below are from `test-single-cycle` branch.

### Decoder: register, immediate, memory and branch control

For the ALU instructions, `funct3` selects the operation, with bit 30 distinguishing `ADD/SUB` and `SRL/SRA` in the appropriate encodings. For immediate instructions I had to make sure bit 30 of an ordinary immediate was **not** interpreted as subtraction: there is no `SUBI`. It only distinguishes `SRLI` and `SRAI` where appropriate.

For branches, the control logic chooses a B-type offset and decides whether to replace `PC + 4` with the branch target. The crucial distinction were signed and unsigned comparisons: `BLT/BGE` use signed less-than and `BLTU/BGEU` use unsigned less-than. 
Before I implemented these decisions directly from the `eq`, `lt` and `ltu` flags; we later moved branch comparison into its dedicated branch unit.

For loads and stores, the decoder selects the address calculation and memory size. Loads must also specify whether the incoming byte/halfword is sign-extended; stores must suppress destination-register writes. `LUI`, `AUIPC`, `JAL` and `JALR` add another distinction: the instruction may change the PC while still writing a completely different value, such as `PC + 4`, into `rd`.

The following decoder blocks are unchanged extracts from the saved `test-single-cycle` source:

```systemverilog
            OPCODE_BRANCH: begin // B-type - Branch instructions - branch if not equal (BNE)
                    if (funct3 == BNE) begin
                        //BNE: override the two required outputs, select B-type immediate for calculating branch target address (PC + offset), and branch if registers are not equal.
                        imm_src = IMM_B;
                        pc_src = ~eq ? PC_OFFSET : PC_PLUS4;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                    else if (funct3 == BEQ) begin // BEQ
                        imm_src = IMM_B;
                        pc_src = eq ? PC_OFFSET : PC_PLUS4;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                    else if (funct3 == BLT) begin // Branch if Less Than
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLT;
                        pc_src = lt ? PC_OFFSET : PC_PLUS4;
                        end
                    else if (funct3 == BGE) begin // Branch if Greater Than or Equal
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLT;
                        pc_src = ~lt ? PC_OFFSET : PC_PLUS4;
                    end
                    else if (funct3 == BLTU) begin // Branch if Less Than Unsigned
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLTU;
                        pc_src = ltu ? PC_OFFSET : PC_PLUS4;
                    end
                    else if (funct3 == BGEU) begin // Branch if Greater Than or Equal Unsigned
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLTU;
                        pc_src = ~ltu ? PC_OFFSET : PC_PLUS4;
                    end
                end
```

```systemverilog
            OPCODE_OP: begin// R-type instruction
                if (funct3 == FUNCT3_ADD_SUB) begin // ADD or SUB based on funct7b5
                    reg_write = 1'b1; // enable register write
                    alu_ctrl = funct7b5 ? ALU_SUB : ALU_ADD; // SUB if funct7b5 is 1, else ADD

                end

                else if (funct3 == FUNCT3_OR) begin // OR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_OR;
                end

                else if (funct3 == FUNCT3_AND) begin // AND
                    reg_write = 1'b1;
                    alu_ctrl = ALU_AND;
                end

                else if (funct3 == FUNCT3_SLT) begin // SLT
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLT;
                end

                else if (funct3 == FUNCT3_SLTU) begin // SLTU
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLTU;
                end

                else if (funct3 == FUNCT3_XOR) begin // XOR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_XOR;
                end

                else if (funct3 == FUNCT3_SLL) begin // SLL
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLL;
                end

                else if (funct3 == FUNCT3_SRL_SRA) begin // SRL or SRA based on funct7b5
                    reg_write = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end

            end
```

The full decoder is below. It also shows the load/store cases, register and immediate operations, writeback selection and all four upper-immediate/jump cases, rather than just the branches.

<details>
<summary><strong>Complete control_unit.sv from  <code>test-single-cycle</code> branch (expand)</strong></summary>

```systemverilog
module control_unit (
    input   logic [6:0]  opcode,
    input   logic [2:0] funct3,
    input   logic eq,
    input   logic funct7b5, //only bit 5 of funct7 needed
    input logic lt,   // Signed: rs1 < rs2
    input logic ltu,  // Unsigned: rs1 < rs2
    output logic reg_write,
    output logic [2:0] imm_src,
    output logic alu_src,
    output logic [3:0] alu_ctrl,
    output logic mem_write,
    output logic [1:0] pc_src,
    output logic [2:0] result_src,
    output types::mem_size_t mem_size,
    output logic mem_signed

);

    import types::*;

    always_comb begin : control_unit_logic

     //default values
        reg_write = 1'b0;
        alu_src = 1'b0;
        alu_ctrl = ALU_ADD;
        imm_src = IMM_I;
        pc_src = PC_PLUS4;
        mem_write = 1'b0;
        result_src = RESULT_ALU;
        mem_size = WORD;
        mem_signed = 1'b0;

        case (opcode)
            OPCODE_OP_IMM: begin // I-type - OP-IMM family: register–immediate ALU instructions
                if (funct3 == FUNCT3_ADD_SUB) begin
                    //ADDI: we override the two required outputs, enable reg write and use immediate value as second ALU operand
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                end
                else if (funct3 == FUNCT3_AND) begin // ANDI - enable reg write, use imm value, set alu to and
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_AND;
                end
                else if (funct3 == FUNCT3_OR) begin // ORI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_OR; // OR
                end
                else if (funct3 == FUNCT3_XOR) begin // XORI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_XOR; // XOR
                end
                else if (funct3 == FUNCT3_SLT) begin // SLTI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLT; // SLT
                end
                else if (funct3 == FUNCT3_SLTU) begin // SLTIU
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLTU; // SLTIU
                end
                else if (funct3 == FUNCT3_SLL) begin // SLLI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLL; // SLL
                end
                else if (funct3 == FUNCT3_SRL_SRA) begin // SRLI or SRAI based on funct7b5
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end
            end

            OPCODE_BRANCH: begin // B-type - Branch instructions - branch if not equal (BNE)
                    if (funct3 == BNE) begin
                        //BNE: override the two required outputs, select B-type immediate for calculating branch target address (PC + offset), and branch if registers are not equal.
                        imm_src = IMM_B;
                        pc_src = ~eq ? PC_OFFSET : PC_PLUS4;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                    else if (funct3 == BEQ) begin // BEQ
                        imm_src = IMM_B;
                        pc_src = eq ? PC_OFFSET : PC_PLUS4;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                    else if (funct3 == BLT) begin // Branch if Less Than
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLT;
                        pc_src = lt ? PC_OFFSET : PC_PLUS4;
                        end
                    else if (funct3 == BGE) begin // Branch if Greater Than or Equal
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLT;
                        pc_src = ~lt ? PC_OFFSET : PC_PLUS4;
                    end
                    else if (funct3 == BLTU) begin // Branch if Less Than Unsigned
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLTU;
                        pc_src = ltu ? PC_OFFSET : PC_PLUS4;
                    end
                    else if (funct3 == BGEU) begin // Branch if Greater Than or Equal Unsigned
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLTU;
                        pc_src = ~ltu ? PC_OFFSET : PC_PLUS4;
                    end
                end

            OPCODE_LOAD: begin // Load instructions
                case (funct3)
                    LOAD_BYTE, LOAD_HALF, LOAD_WORD,
                    LOAD_BYTE_UNSIGNED, LOAD_HALF_UNSIGNED: begin
                        reg_write = 1'b1;
                        alu_src = 1'b1;
                        result_src = RESULT_MEM;
                        mem_signed = (funct3 == LOAD_BYTE || funct3 == LOAD_HALF);
                        if (funct3 == LOAD_BYTE || funct3 == LOAD_BYTE_UNSIGNED)
                            mem_size = BYTE;
                        else if (funct3 == LOAD_HALF || funct3 == LOAD_HALF_UNSIGNED)
                            mem_size = HALF_WORD;
                        else
                            mem_size = WORD;
                    end
                    default: begin end
                endcase
            end


            OPCODE_STORE: begin // Store instructions
                case (funct3)
                    STORE_BYTE, STORE_HALF, STORE_WORD: begin
                        alu_src = 1'b1;
                        imm_src = IMM_S; // Select S-type offset
                        mem_write = 1'b1;
                        if (funct3 == STORE_BYTE)
                            mem_size = BYTE;
                        else if (funct3 == STORE_HALF)
                            mem_size = HALF_WORD;
                        else
                            mem_size = WORD;
                    end
                    default: begin end
                endcase
            end

            OPCODE_OP: begin// R-type instruction
                if (funct3 == FUNCT3_ADD_SUB) begin // ADD or SUB based on funct7b5
                    reg_write = 1'b1; // enable register write
                    alu_ctrl = funct7b5 ? ALU_SUB : ALU_ADD; // SUB if funct7b5 is 1, else ADD

                end

                else if (funct3 == FUNCT3_OR) begin // OR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_OR;
                end

                else if (funct3 == FUNCT3_AND) begin // AND
                    reg_write = 1'b1;
                    alu_ctrl = ALU_AND;
                end

                else if (funct3 == FUNCT3_SLT) begin // SLT
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLT;
                end

                else if (funct3 == FUNCT3_SLTU) begin // SLTU
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLTU;
                end

                else if (funct3 == FUNCT3_XOR) begin // XOR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_XOR;
                end

                else if (funct3 == FUNCT3_SLL) begin // SLL
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLL;
                end

                else if (funct3 == FUNCT3_SRL_SRA) begin // SRL or SRA based on funct7b5
                    reg_write = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end

            end

            OPCODE_LUI: begin // U-type: Load Upper Immediate
                reg_write = 1'b1;
                imm_src = IMM_U;
                result_src = RESULT_IMM;
            end

            OPCODE_AUIPC: begin // U-type: Add Upper Immediate to PC
                reg_write = 1'b1;
                imm_src = IMM_U;
                result_src = RESULT_PC_IMM;
            end

            OPCODE_JAL: begin // J-type: Jump and Link
                reg_write = 1'b1;
                imm_src = IMM_J;
                result_src = RESULT_PC4;
                pc_src = PC_OFFSET;
            end

            OPCODE_JALR: begin // I-type: Jump and Link Register
            if (funct3 == 3'b000) begin
                reg_write = 1'b1;
                imm_src = IMM_I;
                alu_src = 1'b1;
                alu_ctrl = ALU_ADD;
                result_src = RESULT_PC4;
                pc_src = PC_REG;
            end
        end



            default: begin end
        endcase
    end

endmodule
```

</details>

### ALU: signed operations and shift semantics

The ALU has to produce the same result as a 32-bit RISC-V execution unit. The details that took care were comparing signed negative numbers against unsigned values, using arithmetic shift (`>>>`) for `SRA`, and using **only the bottom five bits** of the shift operand. The latter means shift counts act modulo 32 at the hardware input, even if the register contains a larger number.

The complete ALU is short enough to include directly:

```systemverilog
module alu
    import types::*;
#(
    parameter int DATA_WIDTH = 32
) (
    input  logic [3:0]            ALU_Ctrl, // {alt, funct3}, see types.sv
    input  logic [DATA_WIDTH-1:0]  ALU_op1,
    input  logic [DATA_WIDTH-1:0]  ALU_op2,
    output logic [DATA_WIDTH-1:0]  ALU_out
);

    logic [4:0] shamt; // bottom 5 bits are the actual shift amount in RV32I
    assign shamt = ALU_op2[4:0];

    always_comb begin
        case (alu_ctrl_t'(ALU_Ctrl))
            ALU_ADD:    ALU_out = ALU_op1 + ALU_op2;
            ALU_SUB:    ALU_out = ALU_op1 - ALU_op2;
            ALU_SLL:    ALU_out = ALU_op1 << shamt;
            ALU_SLT:    ALU_out = {{(DATA_WIDTH-1){1'b0}}, $signed(ALU_op1) < $signed(ALU_op2)};
            ALU_SLTU:   ALU_out = {{(DATA_WIDTH-1){1'b0}}, ALU_op1 < ALU_op2};
            ALU_XOR:    ALU_out = ALU_op1 ^ ALU_op2;
            ALU_SRL:    ALU_out = ALU_op1 >> shamt;
            ALU_SRA:    ALU_out = $signed(ALU_op1) >>> shamt;
            ALU_OR:     ALU_out = ALU_op1 | ALU_op2;
            ALU_AND:    ALU_out = ALU_op1 & ALU_op2;
            default:    ALU_out = '0;
        endcase
    end

endmodule
```

### Sign extension: five genuinely different immediate layouts

The decoder's `imm_src` signal chooses how `sign_extend.sv` constructs a value for the ALU or PC. I-, S-, B-, U- and J-type instructions do not store the immediate in the same bit positions. In B- and J-types the offset bits are split across the instruction word and the bottom offset bit is implicitly zero. Getting those concatenations wrong changes jump destinations, branch direction and negative offsets.

Here is the complete immediate generator from the archived branch:

```systemverilog
import types::*;
module sign_extend(
    /* verilator lint_off UNUSEDSIGNAL */ // bits [19:12] and [6:0] are unused by these immediate layouts
    input  logic [31:0] curr_instr, //current instr has 12 bit Imms
    /* verilator lint_on UNUSEDSIGNAL */
    input  logic [2:0] imm_src, // 000 = I-type, 001 = B-type, 010 = S-type, 011 = U-type, 100 = J-type
    output logic [31:0] sign_extended_imm //we want to sign extend 12 bit imm by 20 to make 32 bit imms
);

always_comb begin
    case (imm_src)
        IMM_I: begin // I-type instruction
            sign_extended_imm = {{20{curr_instr[31]}}, curr_instr[31:20]}; // concatenate the sign bit upper as the sign bit extended for 20 with the original lower 12 bits to form 32 bit instr
        end
        IMM_B: begin // B-type instruction
            sign_extended_imm = {{19{curr_instr[31]}}, curr_instr[31], curr_instr[7], curr_instr[30:25], curr_instr[11:8], 1'b0}; 
        // B type has scrambled immediate bits
        // Instruction location:  [31]   [7]   [30:25]   [11:8]
        //                          ↓     ↓       ↓         ↓
        // Immediate position:    [12]  [11]   [10:5]    [4:1]   [0 = 0]
        // Prepend 19 copies of instr[31] to sign-extend this 13-bit offset to 32 bits.
        end
        IMM_S: begin // S-type
            sign_extended_imm = {{20{curr_instr[31]}}, curr_instr[31:25], curr_instr[11:7]};
        end
        
        IMM_U: begin // U-type
            sign_extended_imm = {curr_instr[31:12], 12'b0}; // U-type immediate is upper 20 bits, lower 12 bits are zero
        end

        IMM_J: begin // J-type: JAL
            sign_extended_imm = {{11{curr_instr[31]}},
                                curr_instr[31],
                                curr_instr[19:12],
                                curr_instr[20],
                                curr_instr[30:21],
                                1'b0};
end

        default: begin
            sign_extended_imm = 32'b0; // default case
        end
    endcase
end


endmodule
```

### Shared instruction types

The decoder and ALU share named operation values in `types.sv`, rather than relying on unrelated hard-coded numbers. These names cover ALU functions, opcodes, instruction functions, immediate formats, PC selection and writeback sources. One subtle integration risk was updating one enum without updating the corresponding module.

As I extended the reduced processor, I worked on consolidating instruction and control definitions into the shared types.sv package. I introduced enumerated types for ALU operations, opcodes, immediate formats, branch conditions, PC selection and writeback sources. This replaced scattered binary selectors with named constants such as ALU_SLTU, IMM_B and RESULT_PC4, making the interfaces between modules more consistent and easier to debug.

One important detail was preserving the actual RISC-V encodings. Unlike arithmetic funct3 values, branch encodings are not consecutive, so I explicitly assigned the values for BLT, BGE, BLTU and BGEU rather than relying on automatic enum numbering. Separating pc_src, imm_src and result_src also became particularly useful when implementing jumps, where the next PC and register writeback value are calculated differently.

This gave the team a shared set of control definitions as the processor grew, while allowing me to test decoding decisions independently of the final datapath output.

<details>
<summary><strong>Complete types.sv from my saved <code>test-single-cycle</code> branch snapshot (expand)</strong></summary>

```systemverilog
package types;
    typedef enum logic [3:0] {
        ALU_ADD  = 4'b0_000,
        ALU_SLL  = 4'b0_001,
        ALU_SLT  = 4'b0_010,
        ALU_SLTU = 4'b0_011,
        ALU_XOR  = 4'b0_100,
        ALU_SRL  = 4'b0_101,
        ALU_OR   = 4'b0_110,
        ALU_AND  = 4'b0_111,
        ALU_SUB  = 4'b1_000,
        ALU_SRA  = 4'b1_101
    } alu_ctrl_t;

    typedef enum logic [6:0] {
        OPCODE_LOAD   = 7'b0000011,
        OPCODE_OP_IMM = 7'b0010011,
        OPCODE_STORE  = 7'b0100011,
        OPCODE_OP     = 7'b0110011,
        OPCODE_BRANCH = 7'b1100011,
        OPCODE_LUI   = 7'b0110111,
        OPCODE_AUIPC = 7'b0010111,
        OPCODE_JALR = 7'b1100111,
        OPCODE_JAL  = 7'b1101111
    } opcode_t;

    // funct3 for OP / OP-IMM
    typedef enum logic [2:0] {
        FUNCT3_ADD_SUB, FUNCT3_SLL, FUNCT3_SLT, FUNCT3_SLTU,
        FUNCT3_XOR, FUNCT3_SRL_SRA, FUNCT3_OR, FUNCT3_AND
    } funct3_alu_t;

    // funct3 for BRANCH
    typedef enum logic [2:0] {
    BEQ  = 3'b000,
    BNE  = 3'b001,
    BLT  = 3'b100,
    BGE  = 3'b101,
    BLTU = 3'b110,
    BGEU = 3'b111
} branch_t;
//changed because default enum values didnt match correct risc-v encoding for last 4

    typedef enum logic [2:0] {
        LOAD_BYTE          = 3'b000,
        LOAD_HALF          = 3'b001,
        LOAD_WORD          = 3'b010,
        LOAD_BYTE_UNSIGNED = 3'b100,
        LOAD_HALF_UNSIGNED = 3'b101
    } load_funct3_t;

    typedef enum logic [2:0] {
        STORE_BYTE = 3'b000,
        STORE_HALF = 3'b001,
        STORE_WORD = 3'b010
    } store_funct3_t;

    // Memory access width
    typedef enum logic [1:0] {
        BYTE, HALF_WORD, WORD
    } mem_size_t;

    // Immediate format selector for sign_extend
    typedef enum logic [2:0] {
        IMM_I, IMM_B, IMM_S, IMM_U, IMM_J
    } imm_type_t;

    typedef enum logic [1:0] {
        PC_PLUS4,   // Next instruction
        PC_OFFSET,  // PC + imm
        PC_REG      // rs1 + imm
    } pc_src_t;


    typedef enum logic [2:0] {
        RESULT_ALU    = 3'b000,
        RESULT_MEM    = 3'b001,
        RESULT_IMM    = 3'b010,
        RESULT_PC_IMM = 3'b011,
        RESULT_PC4    = 3'b100
} result_src_t;

endpackage
```

</details>

### Upper-immediate and jump control

These four instructions needed more than another ALU case:

| Instruction | What gets written into `rd` | Where execution goes |
| --- | --- | --- |
| `LUI` | The U-type immediate | `PC + 4` |
| `AUIPC` | `PC + U-immediate` | `PC + 4` |
| `JAL` | `PC + 4` | `PC + J-immediate` |
| `JALR` | `PC + 4` | `(rs1 + I-immediate) & ~1` |

For `JALR`, clearing the lowest target bit is an ISA requirement. The link register must get the address of the following instruction, not the address being jumped to. Those two calculations flow through different control paths, so I checked both.

## Testing and evaluation

I used Verilator and GoogleTest for unit testing . The independently checked integrated `single-cycle-CPU` revision passed **26/26 tests**: **4 ALU**, **6 control-unit**, **4 sign-extension**, **5 branch-unit** and **7 CPU integration** cases. The reference-based ALU tests used 2,000 seeded input values per operation, while the immediate tests used 3,000 patterns per format. 

These can be found in the testebench folder of the `control-alu-extension` (not carried to main as individual modular unit tests) I carried out individual unit tests for each module found in the `control-alu-extension` testbench -> tests -> alu.cpp / signextend.cpp / controlunit.cpp 

My tests checked positive and negative operands, signed/unsigned comparisons, shift behaviour, negative branch offsets, load/store widths, illegal defaults, jumps that must skip instructions and jumps that must also write a correct link address.

## Challenges

The hardest errors were not the obvious arithmetic ones. 
An immediate format could be correct in isolation but mapped to the wrong opcode; the ALU could implement signed comparison correctly while the branch unit selected the unsigned flag.
Therefore having worked across the CPU components, and testing the decoder apart from the full CPU, was the main substance of the extension.

## AI Assistance Declaration
I used generative AI tools at the beginning in helping set up my workflow for this modle as my CMake files kept failing and I couldn't get a solution. In my commit/comment, under the .codex file it should show "CMake for Mac", and it helped me intially set up a working system.

---
# 2. Pipeline forwarding

## Responsibility and requirements

Moving to a five-stage pipeline introduces read-after-write hazards: a consumer in Execute can require a value that has not reached the register file. 

I designed and tested the forwarding unit on `exception-handling`, submitted through [PR #17](https://github.com/Uzu-Tech/RISC-V-Team7/pull/17) which eventually was merged into `pipelined-cpu` 



## Implementation

Each Execute operand has its own selection: `00` uses the saved ID/EX value, `10` selects EX/MEM and `01` selects MEM/WB. A newer EX/MEM match always wins over an older MEM/WB producer. If the newer producer is an unready load, the correct answer is to **stall**, not to bypass a stale older value.

[`rtl/forwarding_unit.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/6e8a065da5df36cc00088eb936ff26dd10ee119c/rtl/forwarding_unit.sv)


```mermaid
flowchart TB
    D["Decode's saved operands"] --> M["Execute operand muxes"]
    X["EX/MEM result"] --> M
    W["MEM/WB result"] --> M
    X --> F["Forwarding selector"]
    W --> F
    F --> M
    M --> E["ALU, branch and store data"]
    D --> L["Load-use detector"]
    L --> H["Hold Fetch and Decode, bubble Execute"]
```

In the integrated Execute stage, the selected data feeds the ALU, branch checks and store-data path. 
Decode's source-use flags also feed the stall logic, preventing immediate bits from being mistaken for source registers. 

The hazard unit freezes Fetch and Decode and inserts a bubble for an immediate load-use dependency. 

These integration and stall components are team work, not all changes from my forwarding branch. [Integrated `execute.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/727b0459ed72ca348555fd064efa72713ed4d7e3/rtl/execute.sv) · [Hazard controller](https://github.com/Uzu-Tech/RISC-V-Team7/blob/727b0459ed72ca348555fd064efa72713ed4d7e3/rtl/hazard_unit.sv).

The forwarding source and its later pipeline integration are linked together on `pipelined-cpu`.

## Testing framework

The verification  passed **9/9 forwarding tests** on `pipelined-cpu`, including exhaustive register-number combinations and 100,000 seeded reference checks. A useful case testrf whether the unit refuses a stale older value when EX/MEM contains a newer load that has not completed:

[`verification/tests/forwarding_unit/forwarding_unit.cpp`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/727b0459ed72ca348555fd064efa72713ed4d7e3/verification/tests/forwarding_unit/forwarding_unit.cpp#L124-L133)

<!-- SOURCE-BLOCK:forwarding_test -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/727b0459ed72ca348555fd064efa72713ed4d7e3/verification/tests/forwarding_unit/forwarding_unit.cpp#L124-L133)

<!-- END-SOURCE-BLOCK:forwarding_test -->



## Challenges and decisions

A register-number match wasn't the same as a ready value. 

For instance, an older MEM/WB write to `x5` is irrelevant if the younger EX/MEM instruction is *also* writing `x5`, even if the younger instruction is a load whose value has not arrived. 

That made priority and readiness more important than simply detecting dependencies. Splitting forwarding from stall control also made each module easier to verify in isolation.

---

# 3. Exception detection

## Responsibility and requirements

The `exception-handling` branch implements an `exception_unit.sv` that detects faults in Execute, stores their cause in `mcause` and invalidates the faulting instruction so that it cannot write to registers or memory. 

The following valid instruction continues. This is a **record-and-skip fault-handling extension**, as opposed to a complete machine-mode trap handler. [Commit `1328134`](https://github.com/Uzu-Tech/RISC-V-Team7/commit/1328134bc2715d3082e3c18017ed5606d388939d).

## Implementation

I tightened decoder legality checks for R-type operations, shift-immediates, branches, loads/stores and `JALR`. 

Execute then detects arithmetic overflow in legal signed `ADD`, `ADDI` and `SUB` using the sign of the forwarded operands and result. 

On a fault, `mcause` is updated to **2** for illegal instructions or the **project-specific cause 24** for signed overflow; illegal instruction takes precedence. 

Standard RV32I integer arithmetic wraps rather than trapping on overflow, so this is a deliberate extension, not standard RV32I behaviour.

The fault-register implementation is linked at the pinned exception branch:

[`rtl/exception_unit.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/1328134bc2715d3082e3c18017ed5606d388939d/rtl/exception_unit.sv#L1-L19)

<!-- SOURCE-BLOCK:exception_unit -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/1328134bc2715d3082e3c18017ed5606d388939d/rtl/exception_unit.sv)

<!-- END-SOURCE-BLOCK:exception_unit -->

The signed overflow detector uses the **forwarded operands**, rather than values read earlier in the pipeline that could already be stale. It tests sign changes for addition and subtraction separately:

[`rtl/execute.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/1328134bc2715d3082e3c18017ed5606d388939d/rtl/execute.sv#L59-L69)

<!-- SOURCE-BLOCK:execute_overflow -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/1328134bc2715d3082e3c18017ed5606d388939d/rtl/execute.sv#L59-L69)

<!-- END-SOURCE-BLOCK:execute_overflow -->

The point where the fault changes the datapath is the instruction-valid bit. Rather than allowing a bad instruction to reach Memory or Writeback, Execute sends it forward as invalid. The existing stage controls then suppress its register and memory writes; `csrr rd, mcause` is supported in the limited `CSRRS`/`rs1=x0` form to expose the saved cause to software.

[`rtl/execute.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/1328134bc2715d3082e3c18017ed5606d388939d/rtl/execute.sv#L82-L94)

<!-- SOURCE-BLOCK:execute_exception -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/1328134bc2715d3082e3c18017ed5606d388939d/rtl/execute.sv#L82-L94)

<!-- END-SOURCE-BLOCK:execute_exception -->

```mermaid
flowchart LR
    D[Decode and legality checks] --> E[Execute]
    F[Forwarded ALU operands] --> E
    E --> X{Illegal or overflow?}
    X -- Yes --> M[Update mcause]
    X -- Yes --> V[Clear outgoing valid]
    X -- No --> W[Continue valid instruction]
    V --> G[Memory and WB suppress side effects]
    M --> R[Later CSRR reads cause]
```

## Challenges

The core problem was deciding **when an instruction is no longer allowed to modify architectural state**. 

Reusing the pipeline's valid bit gave a straightforward way to suppress faulting register and memory operations while preserving the normal behaviour of the following instruction. 

A full privileged trap implementation would still require precise fault-PC capture, handler redirection, and priority against branches and stalls

---

# 4. Geometric algebra extension : `GPROD2`

## Background and motivation

My most experimental extension was based on the **geometric algebra**. The motivation for this extension arised out of personal curioisty and exploration into a more useful and novel mathematical technique being applied in machine learning, physics and financial modelling knows as Geometric algebra.


For two vectors in two-dimensional Euclidean geometric algebra,

$$
 ab=(a_xb_x+a_yb_y)+(a_xb_y-a_yb_x)e_{12}.
$$

The scalar component is a dot product; the bivector component is an oriented signed area. They arise from four small multiplications and two sum/difference operations. In scalar code these are expressed as several instructions, while a packed custom operation can expose the arithmetic in parallel. 

HAving been fascinated by the supposed speedup Geometric Algebra can provide for certain machine learning algorithms I read more into how it has been apllied in hardware.
 
I read [Huthmann *et al.* (2010)](https://doi.org/10.4230/DagSemProc.10281.6), who examined mapping geometric algebra to reconfigurable hardware, and [Sudjianto, Narain and Setiawan's Bivector Component Analysis (2026)](https://doi.org/10.2139/ssrn.6281738), which gave the oriented component a meaningful time-series application.

I thus motivated an experimental extension to evaluate the utillity of the speedup provided by geometric algebra over standard linear algebra in a financial time series analysis.

The motivation was not to claim that geometric algebra universally beats matrix multiplication; it was to design a compact instruction and test whether the representation of the problem changes the CPU work required for specific financial time series application.

## Responsibility, architecture and implementation

On `extension-geometric-algebra`, I implemented the `GPROD2` arithmetic kernel and a separate BCA accumulator. Ivan subsequently integrated the custom instruction into the single-cycle top on `matrix-extension`, implemented `MATVEC2`, and prepared the stock-return dataset. I added the accumulator and a disabled lag-one demonstration on both feature lines. .

The instruction packs signed 8-bit coordinates into the low two bytes of each source register. The result packs a signed 16-bit dot value into `[15:0]` and a signed 16-bit wedge value into `[31:16]`. Using the range `[-127,127]` for inputs keeps both lanes in signed 16 bits; unrestricted signed bytes can wrap in the extreme case, so the numerical contract matters.

```mermaid
flowchart TB
    A["rs1[15:0]: signed ax, ay"] --> X["Extract signed 8-bit coordinates"]
    B["rs2[15:0]: signed bx, by"] --> X
    X --> XX["ax * bx"]
    X --> YY["ay * by"]
    X --> XY["ax * by"]
    X --> YX["ay * bx"]
    XX --> D["dot = ax*bx + ay*by"]
    YY --> D
    XY --> W["wedge = ax*by - ay*bx"]
    YX --> W
    D --> OUT["result[15:0] = dot; result[31:16] = wedge"]
    W --> OUT
```

The diagram follows the dot and wedge arithmetic described in the previously reviewed `gprod2.sv`: four independent signed byte products, a sum for the dot output and a difference for the wedge output. It is a combinational 2D vector product, not a full multivector engine or a separately pipelined GPU. The kernel takes two 16-bit packed inputs; the CPU supplies the low halves of its two 32-bit source registers. [`rtl/gprod2.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ffb61da86af658b20f4c8708d67ddb480f610648/rtl/gprod2.sv#L1-L25)

<!-- SOURCE-BLOCK:gprod2 -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ffb61da86af658b20f4c8708d67ddb480f610648/rtl/gprod2.sv)

<!-- END-SOURCE-BLOCK:gprod2 -->

For example, `a=(2,3)` and `b=(4,5)` yield `dot=23` and `wedge=-2`, packed into `0xFFFE0017`. Signed extraction is essential; otherwise a negative return would be interpreted as a large positive byte.

On the integrated `matrix-extension`, both operations use the RISC-V `custom-0` opcode `0x0B` with `funct7=0`. `funct3=000` selects `GPROD2` and `funct3=001` selects Ivan's `MATVEC2`; the decoder routes the result through a dedicated writeback choice. The integration decode is linked below to show where my kernel was used, without attributing Ivan's matrix datapath to me:

[`rtl/control_unit.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ebed9fd45faa3b0418caff0b1091042f2fa15a65/rtl/control_unit.sv#L43-L55)

<!-- SOURCE-BLOCK:matrix_decoder -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ebed9fd45faa3b0418caff0b1091042f2fa15a65/rtl/control_unit.sv#L43-L55)

<!-- END-SOURCE-BLOCK:matrix_decoder -->

### Bivector Component Analysis (BCA)

The financial experiment looks at two series at a nonzero lag. For an ordered pair of assets and a lag `ℓ`, the antisymmetric second-moment entry is

$$
B_{ij}=\frac{1}{2N}\sum_t\left(x_{t,i}x_{t+\ell,j}-x_{t,j}x_{t+\ell,i}\right).
$$

The high output lane of `GPROD2` supplies one term of the numerator. The accumulator sums those wedges over a window and tracks how many valid point pairs were supplied; normalisation is deliberately external. The standalone accumulator module is linked at the recorded commit:

[`rtl/bca_accumulator.sv`](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ffb61da86af658b20f4c8708d67ddb480f610648/rtl/bca_accumulator.sv#L1-L23)

<!-- SOURCE-BLOCK:bca_accumulator -->

[Source at recorded commit](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ffb61da86af658b20f4c8708d67ddb480f610648/rtl/bca_accumulator.sv)

<!-- END-SOURCE-BLOCK:bca_accumulator -->

```mermaid
flowchart TB
    A["Packed returns at time t"] --> G["GPROD2: four signed products"]
    B["Packed returns at time t + lag"] --> G
    G --> D["Low lane: dot"]
    G --> W["High lane: signed wedge"]
    W --> S["Window sum and valid-pair count"]
    S --> Q["Normalisation and inverse scaling"]
```

The hardware computes one ordered pair at one lag. A full multivariate BCA decomposition, eigensystem and financial forecast are outside what this module does. The matrix baseline can obtain the same antisymmetric statistic by forming the lagged cross-moment matrix and subtracting its transpose. That provides a concrete comparison between equivalent mathematics carried through different operand representations.

## Use of AI tools

I used generative AI while researching the geometric-product formulation, and understnanding the mechanics of it in more detail. I also used AI to help brainstorm tests for my developed SystemVerilog, in being able to test the cycle reduction from both branches. However I verified these and implemented the extension in code myself.


### Multivariate financial comparison

On `matrix-extension`, an independent integer oracle was compared with **actual CPU register writeback** from `GPROD2` and `MATVEC2` for the **535 adjacent pairs** in the checked-in, quantised S&P 500 / FTSE return data: **535/535 matched for each instruction**. The first pair produced `0xFF9F000C` (dot `12`, wedge `-97`). [Dataset snapshot](https://github.com/Uzu-Tech/RISC-V-Team7/blob/ebed9fd45faa3b0418caff0b1091042f2fa15a65/data/uci_istanbul_sp_ftse.csv) · 

ADD CYCLE RESULTS HERE @IVAN


## Challenges and final assessment

The interesting trade-off is the input representation. 

With already-prepacked operands both instructions use four products to compute the same two values, so there is no inherent guarantee that the geometric operation is quicker. 

Given two packed daily-return vectors, `GPROD2` can avoid constructing a special matrix row; if data were already stored as a matrix, the trade-off might change. It demonstrates thoeretically Geometric Algebra could provide a speedup but this is also dependent on the type of data and a fair performance comparison would need complete packing/writeback costs, a suitable scalar baseline and hardware timing, not just an instruction count. 

---

# 5. Evaluation and outstanding work

Overall, I really enjoyed this project and learnt a lot! The core part of my contribution was taking the reduced Lab 4 processor towards the 37-instruction RV32I stretch goal. The challenge was less about implementing individual operations than ensuring the control signals, immediate formats and datapath remained consistent as the instruction set expanded. Pipelining introduced another layer of complexity, particularly when the correct operand depended on which instruction had most recently written a register and whether that result was available. Developing independent tests alongside the RTL was important here, as it allowed me to isolate problems which might otherwise have been difficult to identify through CPU-level testing alone.

The geometric algebra extension was the part of the project I found most interesting to pursue beyond the specification. Rather than adding another conventional arithmetic operation, I wanted to investigate whether a different mathematical representation could justify a specialised instruction. It also gave me the opportunity to explore an idea from the research literature and implement it as a custom hardware operation, with a concrete application to multivariate financial time series. The comparison with matrix arithmetic was also a useful reminder that a specialised instruction is only worthwhile if its benefits survive the overheads of using it.
There are several things I would take further with more time. I would benchmark the geometric algebra and matrix approaches using complete programs on equivalent inputs, including the cost of packing data and moving it through memory, rather than comparing the arithmetic kernels in isolation. I would also extend the pipeline verification to more complex interactions between hazards, branches and exceptions, and investigate full trap-vector handling. These are natural next steps because the individual modules are only as useful as their behaviour when integrated into the processor.

What I value most about this project is how far it developed from its starting point. In Lab 4, I could trace the behaviour of the entire reduced processor through two instructions. By the end, I was working on instruction-set extensions, pipeline dependencies, custom mathematical hardware and fault handling, all within the same architecture. The project made the connection between instruction-set design and hardware implementation much more tangible. An instruction is not just an operation written in assembly; it is a set of decisions about data, control and state that the hardware has to make correctly, every time. 
Being able to design it, test and come together as a team to see it all work was a very rewarding feeling!

# 6. Research references

1. Huthmann, J., Müller, P., Stock, F., Hildenbrand, D. and Koch, A. (2010). [*Compiling Geometric Algebra Computations into Reconfigurable Hardware Accelerators*](https://doi.org/10.4230/DagSemProc.10281.6), Dagstuhl Seminar Proceedings.
2. Sudjianto, A., Narain, A. and Setiawan, S. (2026). [*Bivector Component Analysis: A Geometric-Algebraic Decomposition of Symmetric and Oriented Structure in Multivariate Time Series*](https://doi.org/10.2139/ssrn.6281738), SSRN working paper.
3. Akbilgic, O. (2013). [*Istanbul Stock Exchange*](https://archive.ics.uci.edu/dataset/247/istanbul+stock+exchange), UCI Machine Learning Repository.
4. Patterson, D. A. and Hennessy, J. L., *Computer Organization and Design*, §4.7 (forwarding) and §4.9 (exceptions). The supplied 2014 edition explains MIPS exceptions, so RISC-V trap semantics must be checked separately.
5. RISC-V International, [RV32I Base Integer ISA](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) and the [Privileged Architecture](https://docs.riscv.org/reference/isa/_attachments/riscv-privileged.pdf).
