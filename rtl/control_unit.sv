/* verilator lint_off UNUSEDSIGNAL */  // rs1 and rs2 are not decoded here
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
                branch_type: branch_t'(instr.funct3)};

        mem = '{write:       1'b0,
                size:        mem_size_t'(instr.funct3[1:0]),  // Only matters for loads/stores
                is_signed:   !instr.funct3[2]};

        wb  = '{rd:          instr.rd,
                reg_write:   1'b0,
                result_src:  RESULT_ALU};

        case (instr.opcode)
            OPCODE_OP_IMM: begin // ADDI, SLTI, ..., SRAI
                wb.reg_write = 1'b1;
                ex.alu_src   = 1'b1;
                // funct7b5 only selects SRAI here; there is no SUBI.
                ex.alu_ctrl  = alu_ctrl_t'({instr.funct7[5] && instr.funct3 == FUNCT3_SRL_SRA,
                                            instr.funct3});
            end

            OPCODE_OP: begin // R-type: funct7b5 selects SUB / SRA
                wb.reg_write = 1'b1;
                ex.alu_ctrl  = alu_ctrl_t'({instr.funct7[5], instr.funct3});
            end

            OPCODE_BRANCH: begin
                imm_src   = IMM_B;
                ex.pc_src = PC_BRANCH;
            end

            OPCODE_LOAD: begin
                wb.reg_write  = 1'b1;
                wb.result_src = RESULT_MEM;
                ex.alu_src    = 1'b1;
            end

            OPCODE_STORE: begin
                imm_src    = IMM_S;
                ex.alu_src = 1'b1;
                mem.write  = 1'b1;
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
                ex.pc_src     = PC_REG;
                wb.reg_write  = 1'b1;
                wb.result_src = RESULT_PC4;
            end

            default: ;
        endcase
    end
endmodule
