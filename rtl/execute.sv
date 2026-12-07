module execute
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  decode_data_t    decoded_E,
    input  writeback_data_t result_M,
    input  writeback_data_t result_W,
    input  logic            mem_result_ready,
    output execute_data_t   executed_E,
    output logic            redirect,
    output logic [31:0]     redirect_pc
);
    // Select codes produced by forwarding_unit for each source operand.
    localparam logic [1:0] FROM_MEMORY = 2'b10;
    localparam logic [1:0] FROM_WRITEBACK = 2'b01;
    logic [1:0] forward_a, forward_b;
    logic [31:0] rs1_forwarded, rs2_forwarded, alu_operand_b, alu_result;
    logic signed_overflow, fault;
    logic [31:0] mcause;

    forwarding_unit u_forwarding_unit (
        .rs1_ex           (decoded_E.rs1),
        .rs2_ex           (decoded_E.rs2),
        .uses_rs1_ex      (decoded_E.uses_rs1),
        .uses_rs2_ex      (decoded_E.uses_rs2),
        .rd_mem           (result_M.rd),
        .reg_write_mem    (result_M.reg_write),
        .mem_result_ready (mem_result_ready),
        .rd_wb            (result_W.rd),
        .reg_write_wb     (result_W.reg_write),
        .forward_a        (forward_a),
        .forward_b        (forward_b)
    );

    always_comb begin
        case (forward_a)
            FROM_MEMORY:    rs1_forwarded = result_M.value;
            FROM_WRITEBACK: rs1_forwarded = result_W.value;
            default:        rs1_forwarded = decoded_E.rs1_value;
        endcase

        case (forward_b)
            FROM_MEMORY:    rs2_forwarded = result_M.value;
            FROM_WRITEBACK: rs2_forwarded = result_W.value;
            default:        rs2_forwarded = decoded_E.rs2_value;
        endcase
    end

    assign alu_operand_b = decoded_E.alu_src ? decoded_E.imm : rs2_forwarded;

    alu u_alu (
        .ALU_Ctrl (decoded_E.alu_ctrl),
        .ALU_op1  (rs1_forwarded),
        .ALU_op2  (alu_operand_b),
        .ALU_out  (alu_result)
    );

    // Addition can overflow for equal operand signs, subtraction for opposite signs.
    // In either case the wrapped result has the opposite sign to the first operand.
    always_comb begin
        signed_overflow = 1'b0;
        if (decoded_E.check_overflow && (alu_result[31] != rs1_forwarded[31])) begin
            if (decoded_E.alu_ctrl == ALU_SUB)
                signed_overflow = rs1_forwarded[31] != alu_operand_b[31];
            else
                signed_overflow = rs1_forwarded[31] == alu_operand_b[31];
        end
    end

    branch_unit u_branch_unit (
        .pc          (decoded_E.pc),
        .rs1         (rs1_forwarded),
        .rs2         (rs2_forwarded),
        .imm         (decoded_E.imm),
        .branch_type (branch_t'(decoded_E.funct3)),
        .pc_src      (decoded_E.pc_src),
        .redirect    (redirect),
        .redirect_pc (redirect_pc)
    );

    exception_unit u_exception_unit (
        .clk      (clk),
        .rst      (rst),
        .valid    (decoded_E.valid),
        .illegal  (decoded_E.illegal),
        .overflow (signed_overflow),
        .fault    (fault),
        .mcause   (mcause)
    );

    // A fault skips this instruction. The following instruction proceeds normally.
    assign executed_E.valid = decoded_E.valid && !fault;
    assign executed_E.alu_result = decoded_E.read_mcause ? mcause : alu_result;
    assign executed_E.store_data = rs2_forwarded;
    assign executed_E.pc = decoded_E.pc;
    assign executed_E.imm = decoded_E.imm;
    assign executed_E.rd = decoded_E.rd;
    assign executed_E.mem_write = decoded_E.mem_write;
    assign executed_E.mem_size = decoded_E.mem_size;
    assign executed_E.mem_signed = decoded_E.mem_signed;
    assign executed_E.reg_write = decoded_E.reg_write;
    assign executed_E.result_src = decoded_E.result_src;

endmodule
