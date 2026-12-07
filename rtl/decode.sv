module decode
    import types::*;
(
    input  instruction_t    instr_D,
    input  logic [31:0]      pc_D,
    input  logic             valid_D,
    input  logic [31:0]      rs1_read_D,
    input  logic [31:0]      rs2_read_D,
    input  writeback_data_t result_W,
    output decode_data_t    decoded_D
);
    localparam logic [11:0] CSR_MCAUSE = 12'h342;

    imm_type_t imm_src;
    logic writes_nonzero_rd;
    logic reg_write, illegal_encoding, read_mcause, illegal;

    control_unit u_control_unit (
        .opcode    (instr_D.opcode),
        .funct3    (instr_D.funct3),
        .funct7    (instr_D.funct7),
        .reg_write (reg_write),
        .alu_src   (decoded_D.alu_src),
        .alu_ctrl  (decoded_D.alu_ctrl),
        .imm_src   (imm_src),
        .pc_src    (decoded_D.pc_src),
        .result_src(decoded_D.result_src),
        .mem_write (decoded_D.mem_write),
        .mem_size  (decoded_D.mem_size),
        .mem_signed(decoded_D.mem_signed),
        .illegal_encoding(illegal_encoding)
    );

    sign_extend u_sign_ext (
        .curr_instr       (instr_D),
        .imm_src          (imm_src),
        .sign_extended_imm(decoded_D.imm)
    );

    assign decoded_D.valid = valid_D;
    assign decoded_D.pc = pc_D;
    assign decoded_D.rs1 = instr_D.rs1;
    assign decoded_D.rs2 = instr_D.rs2;
    assign decoded_D.rd = instr_D.rd;
    assign decoded_D.funct3 = instr_D.funct3;

    // The only supported SYSTEM instruction is csrr rd, mcause (CSRRS with rs1=x0).
    assign read_mcause = (instr_D.opcode == OPCODE_SYSTEM) &&
        (instr_D.funct3 == FUNCT3_CSRRS) && (instr_D.rs1 == 5'd0) &&
        ({instr_D.funct7, instr_D.rs2} == CSR_MCAUSE);
    assign illegal = illegal_encoding && !read_mcause;
    assign decoded_D.illegal = illegal;
    assign decoded_D.read_mcause = read_mcause;
    assign decoded_D.reg_write = reg_write || read_mcause;
    assign decoded_D.check_overflow = !illegal &&
        (instr_D.opcode inside {OPCODE_OP, OPCODE_OP_IMM}) && instr_D.funct3 == FUNCT3_ADD_SUB;

    // Use the new value when Decode reads a register that Write Back updates on this edge.
    assign writes_nonzero_rd = result_W.reg_write && result_W.rd != 5'd0;
    assign decoded_D.rs1_value = (writes_nonzero_rd && result_W.rd == instr_D.rs1)
                                ? result_W.value : rs1_read_D;
    assign decoded_D.rs2_value = (writes_nonzero_rd && result_W.rd == instr_D.rs2)
                                ? result_W.value : rs2_read_D;

    assign decoded_D.uses_rs1 = !illegal && (instr_D.opcode inside {
        OPCODE_OP, OPCODE_OP_IMM, OPCODE_LOAD, OPCODE_STORE, OPCODE_BRANCH, OPCODE_JALR
    });
    assign decoded_D.uses_rs2 = !illegal &&
        (instr_D.opcode inside {OPCODE_OP, OPCODE_STORE, OPCODE_BRANCH});

endmodule
