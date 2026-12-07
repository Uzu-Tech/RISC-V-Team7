module control_unit
    import types::*;
(
    input   logic [6:0]     opcode,
    input   logic [2:0]     funct3,
    input   logic [6:0]     funct7,
    output  logic           reg_write,
    output  imm_type_t      imm_src,
    output  logic           alu_src,
    output  alu_ctrl_t      alu_ctrl,
    output  logic           mem_write,
    output  pc_src_t        pc_src,
    output  result_src_t    result_src,
    output  mem_size_t      mem_size,
    output  logic           mem_signed,
    output  logic           illegal_encoding

);
    localparam logic [6:0] FUNCT7_BASE = 7'b0000000;
    localparam logic [6:0] FUNCT7_ALT  = 7'b0100000;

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
        illegal_encoding = 1'b0;

        case (opcode)
            OPCODE_OP_IMM: begin // I-type ALU: ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
                // Only shifts reserve bits in the immediate.
                if ((funct3 == FUNCT3_SLL && funct7 != FUNCT7_BASE) ||
                    (funct3 == FUNCT3_SRL_SRA && !(funct7 inside {FUNCT7_BASE, FUNCT7_ALT}))) begin
                    illegal_encoding = 1'b1;
                end else begin
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = alu_ctrl_t'({funct7[5] && funct3 == FUNCT3_SRL_SRA, funct3});
                end
            end

            OPCODE_OP: begin // R-type ALU: alternate funct7 is defined only for SUB and SRA.
                if (funct7 == FUNCT7_BASE ||
                    (funct7 == FUNCT7_ALT && funct3 inside {FUNCT3_ADD_SUB, FUNCT3_SRL_SRA})) begin
                    reg_write = 1'b1;
                    alu_ctrl = alu_ctrl_t'({funct7[5], funct3});
                end else begin
                    illegal_encoding = 1'b1;
                end
            end

            OPCODE_BRANCH: begin // B-type: branch_unit compares rs1/rs2 using funct3
                if (funct3 inside {BEQ, BNE, BLT, BGE, BLTU, BGEU}) begin
                    imm_src = IMM_B;
                    pc_src = PC_BRANCH;
                end else begin
                    illegal_encoding = 1'b1;
                end
            end

            OPCODE_LOAD: begin // funct3[1:0] = size, funct3[2] = unsigned
                if (funct3 inside {3'b000, 3'b001, 3'b010, 3'b100, 3'b101}) begin
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    result_src = RESULT_MEM;
                    mem_size = mem_size_t'(funct3[1:0]);
                    mem_signed = ~funct3[2];
                end else begin
                    illegal_encoding = 1'b1;
                end
            end

            OPCODE_STORE: begin // funct3[1:0] = size
                if (funct3 inside {3'b000, 3'b001, 3'b010}) begin
                    alu_src = 1'b1;
                    imm_src = IMM_S;
                    mem_write = 1'b1;
                    mem_size = mem_size_t'(funct3[1:0]);
                end else begin
                    illegal_encoding = 1'b1;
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
                    result_src = RESULT_PC4;
                    pc_src = PC_REG;
                end else begin
                    illegal_encoding = 1'b1;
                end
            end

            default: illegal_encoding = 1'b1;
        endcase
    end

endmodule
