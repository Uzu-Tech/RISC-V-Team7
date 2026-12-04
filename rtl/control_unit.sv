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
    output  logic           mem_signed

);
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
            OPCODE_OP_IMM: begin
                reg_write = 1'b1;
                alu_src = 1'b1;
                alu_ctrl = alu_ctrl_t'({funct7[5] && funct3 == FUNCT3_SRL_SRA, funct3});
            end

            OPCODE_OP: begin
                reg_write = 1'b1;
                alu_ctrl = alu_ctrl_t'({funct7[5], funct3});
            end

            OPCODE_CUSTOM_0: begin
                case ({funct7, funct3})
                    10'b0000000_000: begin
                        reg_write = 1'b1;
                        result_src = RESULT_GPROD2;
                    end
                    10'b0000000_001: begin
                        reg_write = 1'b1;
                        result_src = RESULT_MATVEC2;
                    end
                    default: begin end
                endcase
            end

            OPCODE_BRANCH: begin // B-type: branch_unit compares rs1/rs2 using funct3
                imm_src = IMM_B;
                pc_src = PC_BRANCH;
            end

            OPCODE_LOAD: begin // funct3[1:0] = size, funct3[2] = unsigned
                reg_write = 1'b1;
                alu_src = 1'b1;
                result_src = RESULT_MEM;
                mem_size = mem_size_t'(funct3[1:0]);
                mem_signed = ~funct3[2];
            end

            OPCODE_STORE: begin // funct3[1:0] = size
                alu_src = 1'b1;
                imm_src = IMM_S;
                mem_write = 1'b1;
                mem_size = mem_size_t'(funct3[1:0]);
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
                reg_write = 1'b1;
                imm_src = IMM_I;
                alu_src = 1'b1;
                result_src = RESULT_PC4;
                pc_src = PC_REG;
            end

            default: begin end
        endcase
    end

endmodule
