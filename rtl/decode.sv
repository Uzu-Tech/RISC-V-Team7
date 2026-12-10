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
    imm_type_t imm_src;
    logic writes_nonzero_rd, modmulq;
    keccak_op_t keccak_op;

    control_unit u_control_unit (
        .opcode    (instr_D.opcode),
        .funct3    (instr_D.funct3),
        .funct7    (instr_D.funct7),
        .reg_write (decoded_D.reg_write),
        .alu_src   (decoded_D.alu_src),
        .alu_ctrl  (decoded_D.alu_ctrl),
        .muldiv    (decoded_D.muldiv),
        .modmulq   (modmulq),
        .keccak_op (keccak_op),
        .imm_src   (imm_src),
        .pc_src    (decoded_D.pc_src),
        .result_src(decoded_D.result_src),
        .mem_write (decoded_D.mem_write),
        .mem_size  (decoded_D.mem_size),
        .mem_signed(decoded_D.mem_signed)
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
    assign decoded_D.modmulq = modmulq;
    assign decoded_D.keccak_op = keccak_op;

    // Use the new value when Decode reads a register that Write Back updates on this edge.
    assign writes_nonzero_rd = result_W.reg_write && result_W.rd != 5'd0;
    assign decoded_D.rs1_value = (writes_nonzero_rd && result_W.rd == instr_D.rs1)
                                ? result_W.value : rs1_read_D;
    assign decoded_D.rs2_value = (writes_nonzero_rd && result_W.rd == instr_D.rs2)
                                ? result_W.value : rs2_read_D;

    assign decoded_D.uses_rs1 = modmulq || (keccak_op inside {KECCAK_WRITE, KECCAK_READ, KECCAK_ROUND, KECCAK_XOR}) || (instr_D.opcode inside {
        OPCODE_OP, OPCODE_OP_IMM, OPCODE_LOAD, OPCODE_STORE, OPCODE_BRANCH, OPCODE_JALR
    });
    assign decoded_D.uses_rs2 = modmulq || (keccak_op inside {KECCAK_WRITE, KECCAK_XOR}) || (instr_D.opcode inside {
        OPCODE_OP, OPCODE_STORE, OPCODE_BRANCH
    });

endmodule
