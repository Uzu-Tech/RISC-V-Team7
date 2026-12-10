module decode
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  fetch_data_t     fetched_data,
    input  writeback_data_t wb_data,        // Instruction in Write Back: writes the register file.

    output decode_data_t    decoded_data,
    output logic [31:0]     a0
);
    instruction_t instr;
    imm_type_t    imm_src;
    ex_ctrl_t     ex;
    logic [31:0]  rs1_value, rs2_value;

    assign instr = fetched_data.instr;

    regfile u_regfile (
        .clk        (clk),
        .read_addr1 (instr.rs1),
        .read_addr2 (instr.rs2),
        .write_addr (wb_data.rd),
        .write_en   (wb_data.reg_write && !rst),
        .write_data (wb_data.value),

        .read_data1 (rs1_value),
        .read_data2 (rs2_value),
        .a0         (a0)
    );

    // Use the new value when Decode reads a register that Write Back updates on this edge.
    function automatic logic [31:0] read_reg(logic [4:0] addr, logic [31:0] reg_value);
        return writes_reg(wb_data, addr) ? wb_data.value : reg_value;
    endfunction

    control_unit u_control_unit (
        .instr   (instr),

        .imm_src (imm_src),
        .ex      (ex),
        .mem     (decoded_data.mem),
        .wb      (decoded_data.wb)
    );

    sign_extend u_sign_ext (
        .curr_instr        (instr),
        .imm_src           (imm_src),

        .sign_extended_imm (decoded_data.imm)
    );

    assign decoded_data.ex      = ex;
    assign decoded_data.valid   = fetched_data.valid;
    assign decoded_data.pc      = fetched_data.pc;
    assign decoded_data.bp_pred = fetched_data.bp_pred;

    assign decoded_data.rs1 = '{
        addr:  instr.rs1,
        value: read_reg(instr.rs1, rs1_value),
        used:  !ex.illegal && (instr.opcode inside {OPCODE_OP, OPCODE_OP_IMM, OPCODE_LOAD,
                                                    OPCODE_STORE, OPCODE_BRANCH, OPCODE_JALR}
            || ex.modmulq || ex.ga_op != GA_NONE
            || ex.keccak_op inside {KECCAK_WRITE, KECCAK_READ, KECCAK_ROUND, KECCAK_XOR})
    };

    assign decoded_data.rs2 = '{
        addr:  instr.rs2,
        value: read_reg(instr.rs2, rs2_value),
        used:  !ex.illegal && (instr.opcode inside {OPCODE_OP, OPCODE_STORE, OPCODE_BRANCH}
            || ex.modmulq || ex.ga_op != GA_NONE
            || ex.keccak_op inside {KECCAK_WRITE, KECCAK_XOR})
    };

endmodule
