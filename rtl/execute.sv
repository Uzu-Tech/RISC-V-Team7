module execute
    import types::*;
(
    input  decode_data_t    decoded_data,
    input  logic            stall,          // Held in Execute this cycle: take effect later
    input  writeback_data_t wb_data_M,      // For forwarding
    input  writeback_data_t wb_data_W,

    output execute_data_t   executed_data,
    output redirect_t       redirect,
    output bp_update_t      bp_update
);
    logic [31:0] pc_plus4, rs1_value, rs2_value, alu_b, alu_out, result;

    assign pc_plus4 = decoded_data.pc + 32'd4;

    forwarding_unit u_forwarding_unit (
        .rs1       (decoded_data.rs1),
        .rs2       (decoded_data.rs2),
        .wb_data_M (wb_data_M),
        .wb_data_W (wb_data_W),

        .rs1_value (rs1_value),
        .rs2_value (rs2_value)
    );

    assign alu_b = decoded_data.ex.alu_src ? decoded_data.imm : rs2_value;

    alu u_alu (
        .ALU_Ctrl (decoded_data.ex.alu_ctrl),
        .ALU_op1  (rs1_value),
        .ALU_op2  (alu_b),

        .ALU_out  (alu_out)
    );

    branch_unit u_branch_unit (
        .valid       (decoded_data.valid && !stall),
        .pc          (decoded_data.pc),
        .pc_plus4    (pc_plus4),
        .rs1         (rs1_value),
        .rs2         (rs2_value),
        .imm         (decoded_data.imm),
        .branch_type (decoded_data.ex.branch_type),
        .pc_src      (decoded_data.ex.pc_src),
        .bp_pred     (decoded_data.bp_pred),

        .redirect    (redirect),
        .bp_update   (bp_update)
    );

    // Pick every non-load result here, so later stages need no PC or immediate.
    always_comb begin
        case (decoded_data.wb.result_src)
            RESULT_PC4:    result = pc_plus4;
            RESULT_IMM:    result = decoded_data.imm;
            RESULT_PC_IMM: result = decoded_data.pc + decoded_data.imm;
            default:       result = alu_out;    // ALU ops, and the address for loads/stores.
        endcase
    end

    assign executed_data = '{
        valid:      decoded_data.valid,
        pc:         decoded_data.pc,
        result:     result,
        store_data: rs2_value,
        mem:        decoded_data.mem,
        wb:         decoded_data.wb
    };

endmodule
