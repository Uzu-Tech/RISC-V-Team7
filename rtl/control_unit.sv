module control_unit
    import types::*;
(
    input  instruction_t instr,

    output imm_type_t    imm_src,   // Only Decode uses this, so it's not in a group
    output ex_ctrl_t     ex,
    output mem_ctrl_t    mem,
    output wb_ctrl_t     wb
);
    always_comb begin
        // Defaults to a NOP
        imm_src = IMM_I;
        ex  = '{alu_ctrl:    ALU_ADD,
                alu_src:     1'b0,
                pc_src:      PC_PLUS4,
                branch_type: branch_t'(instr.funct3),
                muldiv:      1'b0,
                muldiv_op:   funct3_muldiv_t'(instr.funct3),
                modmulq:     1'b0,
                keccak_op:   KECCAK_IDLE,
                ga_op:       GA_NONE,
                illegal:     1'b0,
                check_overflow: 1'b0,
                read_mcause: 1'b0};

        mem = '{write:       1'b0,
                size:        mem_size_t'(instr.funct3[1:0]),  // Only matters for loads/stores
                is_signed:   !instr.funct3[2]};

        wb  = '{rd:          instr.rd,
                reg_write:   1'b0,
                result_src:  RESULT_ALU};

        case (instr.opcode)
            OPCODE_OP_IMM: begin // ADDI, SLTI, ..., SRAI
                // Only the shifts reserve the top bits of the immediate.
                if ((instr.funct3 == FUNCT3_SLL && instr.funct7 != FUNCT7_BASE) ||
                    (instr.funct3 == FUNCT3_SRL_SRA &&
                     !(instr.funct7 inside {FUNCT7_BASE, FUNCT7_ALT}))) begin
                    ex.illegal = 1'b1;
                end else begin
                    wb.reg_write      = 1'b1;
                    ex.alu_src        = 1'b1;
                    ex.check_overflow = instr.funct3 == FUNCT3_ADD_SUB;
                    // funct7b5 only selects SRAI here; there is no SUBI.
                    ex.alu_ctrl = alu_ctrl_t'({instr.funct7[5] && instr.funct3 == FUNCT3_SRL_SRA,
                                               instr.funct3});
                end
            end

            OPCODE_OP: begin // R-type: funct7 picks the instruction group
                case (instr.funct7)
                    FUNCT7_BASE: begin // RV32I
                        wb.reg_write      = 1'b1;
                        ex.alu_ctrl       = alu_ctrl_t'({1'b0, instr.funct3});
                        ex.check_overflow = instr.funct3 == FUNCT3_ADD_SUB;
                    end
                    FUNCT7_ALT: begin // SUB and SRA only
                        if (instr.funct3 inside {FUNCT3_ADD_SUB, FUNCT3_SRL_SRA}) begin
                            wb.reg_write      = 1'b1;
                            ex.alu_ctrl       = alu_ctrl_t'({1'b1, instr.funct3});
                            ex.check_overflow = instr.funct3 == FUNCT3_ADD_SUB;
                        end else begin
                            ex.illegal = 1'b1;
                        end
                    end
                    FUNCT7_MULDIV: begin // RV32M: only the multiplies (funct3[2] = 0) exist
                        ex.muldiv    = !instr.funct3[2];
                        wb.reg_write = !instr.funct3[2];
                        ex.illegal   = instr.funct3[2];
                    end
                    default: ex.illegal = 1'b1;
                endcase
            end

            OPCODE_CUSTOM0: begin // MODMULQ
                ex.modmulq   = instr.funct3 == FUNCT3_MODMULQ && instr.funct7 == FUNCT7_MODMULQ;
                wb.reg_write = ex.modmulq;
                ex.illegal   = !ex.modmulq;
            end

            OPCODE_CUSTOM1: begin // Keccak state operations
                if (instr.funct7 == 7'b0) begin
                    case (instr.funct3)
                        FUNCT3_KWR:    ex.keccak_op = KECCAK_WRITE;
                        FUNCT3_KRD: begin
                            ex.keccak_op = KECCAK_READ;
                            wb.reg_write = 1'b1;
                        end
                        FUNCT3_KROUND: ex.keccak_op = KECCAK_ROUND;
                        FUNCT3_KXOR:   ex.keccak_op = KECCAK_XOR;
                        FUNCT3_KCLEAR: ex.keccak_op = KECCAK_CLEAR;
                        FUNCT3_KPERM:  ex.keccak_op = KECCAK_PERMUTE;
                        default:       ex.illegal   = 1'b1;
                    endcase
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            OPCODE_CUSTOM2: begin // GPROD2, MATVEC2
                if (instr.funct7 == 7'b0 && instr.funct3 == FUNCT3_GPROD2) begin
                    ex.ga_op     = GA_GPROD2;
                    wb.reg_write = 1'b1;
                end else if (instr.funct7 == 7'b0 && instr.funct3 == FUNCT3_MATVEC2) begin
                    ex.ga_op     = GA_MATVEC2;
                    wb.reg_write = 1'b1;
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            OPCODE_BRANCH: begin
                if (instr.funct3 inside {BEQ, BNE, BLT, BGE, BLTU, BGEU}) begin
                    imm_src   = IMM_B;
                    ex.pc_src = PC_BRANCH;
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            OPCODE_LOAD: begin // LB, LH, LW, LBU, LHU
                if (instr.funct3 inside {3'b000, 3'b001, 3'b010, 3'b100, 3'b101}) begin
                    wb.reg_write  = 1'b1;
                    wb.result_src = RESULT_MEM;
                    ex.alu_src    = 1'b1;
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            OPCODE_STORE: begin // SB, SH, SW
                if (instr.funct3 inside {3'b000, 3'b001, 3'b010}) begin
                    imm_src    = IMM_S;
                    ex.alu_src = 1'b1;
                    mem.write  = 1'b1;
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            OPCODE_LUI: begin
                imm_src       = IMM_U;
                wb.reg_write  = 1'b1;
                wb.result_src = RESULT_IMM;
            end

            OPCODE_AUIPC: begin
                imm_src       = IMM_U;
                wb.reg_write  = 1'b1;
                wb.result_src = RESULT_PC_IMM;
            end

            OPCODE_JAL: begin
                imm_src       = IMM_J;
                ex.pc_src     = PC_OFFSET;
                wb.reg_write  = 1'b1;
                wb.result_src = RESULT_PC4;
            end

            OPCODE_JALR: begin
                if (instr.funct3 == 3'b000) begin
                    ex.pc_src     = PC_REG;
                    wb.reg_write  = 1'b1;
                    wb.result_src = RESULT_PC4;
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            OPCODE_SYSTEM: begin // Only csrr rd, mcause (CSRRS with rs1 = x0)
                if (instr.funct3 == FUNCT3_CSRRS && instr.rs1 == 5'd0 &&
                    {instr.funct7, instr.rs2} == CSR_MCAUSE) begin
                    ex.read_mcause = 1'b1;
                    wb.reg_write   = 1'b1;
                end else begin
                    ex.illegal = 1'b1;
                end
            end

            default: ex.illegal = 1'b1;
        endcase
    end
endmodule
