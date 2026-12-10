module control_unit
    import types::*;
(
    input   logic [6:0]     opcode,
    input   logic [2:0]     funct3,
    input   logic [6:0]     funct7,   // full funct7: R-type instructions are told apart by it
    output  logic           reg_write,
    output  imm_type_t      imm_src,
    output  logic           alu_src,
    output  alu_ctrl_t      alu_ctrl,
    output  logic           muldiv,
    output  logic           modmulq,
    output  keccak_op_t     keccak_op,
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
        muldiv = 1'b0;
        modmulq = 1'b0;
        keccak_op = KECCAK_IDLE;
        imm_src = IMM_I;
        pc_src = PC_PLUS4;
        mem_write = 1'b0;
        result_src = RESULT_ALU;
        mem_size = WORD;
        mem_signed = 1'b0;

        case (opcode)
            OPCODE_OP_IMM: begin // I-type ALU: ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
                reg_write = 1'b1;
                alu_src = 1'b1;
                // so it only selects the alternate op for SRAI (There is no SUBI just ADDI).
                // Only funct7[5]: for every other I-type op these bits are the top of the immediate.
                alu_ctrl = alu_ctrl_t'({funct7[5] && funct3 == FUNCT3_SRL_SRA, funct3});
            end

            OPCODE_OP: begin // R-type: funct7 picks the instruction group
                case (funct7)
                    FUNCT7_BASE,
                    FUNCT7_ALT: begin // RV32I ALU: funct7[5] selects SUB / SRA
                        reg_write = 1'b1;
                        alu_ctrl = alu_ctrl_t'({funct7[5], funct3});
                    end
                    FUNCT7_MULDIV: begin // RV32M: multiply, divide, or remainder
                        muldiv = 1'b1;
                        reg_write = 1'b1;
                    end
                    default: begin end // unsupported: no register write
                endcase
            end

            OPCODE_CUSTOM0: begin
                modmulq = (funct3 == FUNCT3_MODMULQ && funct7 == FUNCT7_MODMULQ);
                reg_write = modmulq;
            end

            OPCODE_CUSTOM1: begin
                if (funct7 == 7'b0) begin
                    case (funct3)
                        FUNCT3_KWR: keccak_op = KECCAK_WRITE;
                        FUNCT3_KRD: begin
                            keccak_op = KECCAK_READ;
                            reg_write = 1'b1;
                        end
                        FUNCT3_KROUND: keccak_op = KECCAK_ROUND;
                        FUNCT3_KXOR:   keccak_op = KECCAK_XOR;
                        FUNCT3_KCLEAR: keccak_op = KECCAK_CLEAR;
                        FUNCT3_KPERM:  keccak_op = KECCAK_PERMUTE;
                        default: begin end
                    endcase
                end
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
