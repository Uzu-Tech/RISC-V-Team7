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
    output logic            stall_ex,
    output logic            redirect,
    output logic [31:0]     redirect_pc
);
    // Select codes produced by forwarding_unit for each source operand.
    localparam logic [1:0] FROM_MEMORY = 2'b10;
    localparam logic [1:0] FROM_WRITEBACK = 2'b01;
    logic [1:0] forward_a, forward_b;
    logic [31:0] rs1_forwarded, rs2_forwarded, alu_operand_b;
    logic [31:0] alu_result, multiply_result, divide_result, keccak_result;
    logic signed [15:0] modq_result;
    logic multiply_op, divide_op, divide_done, keccak_stall;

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

    assign multiply_op = decoded_E.valid && decoded_E.muldiv && decoded_E.funct3 <= FUNCT3_MULHU;
    assign divide_op = decoded_E.valid && decoded_E.muldiv && decoded_E.funct3 >= FUNCT3_DIV;
    assign stall_ex = (divide_op && !divide_done) || keccak_stall;

    multiply u_multiply (
        .funct3 (decoded_E.funct3),
        .a      (rs1_forwarded),
        .b      (rs2_forwarded),
        .result (multiply_result)
    );

    divide u_divide (
        .clk    (clk),
        .rst    (rst),
        .start  (divide_op && !divide_done),
        .funct3 (decoded_E.funct3),
        .a      (rs1_forwarded),
        .b      (rs2_forwarded),
        .done   (divide_done),
        .result (divide_result)
    );

    modq u_modq (
        .a      (rs1_forwarded[15:0]),
        .b      (rs2_forwarded[15:0]),
        .result (modq_result)
    );
    keccak u_keccak (
        .clk        (clk),
        .rst        (rst),
        .valid      (decoded_E.valid),
        .op         (decoded_E.keccak_op),
        .index      (rs1_forwarded),
        .write_word (rs2_forwarded),
        .read_word  (keccak_result),
        .stall      (keccak_stall)
    );

    always_comb begin
        executed_E.alu_result = alu_result;
        if (multiply_op)
            executed_E.alu_result = multiply_result;
        else if (divide_op)
            executed_E.alu_result = divide_result;
        else if (decoded_E.modmulq)
            executed_E.alu_result = {{16{modq_result[15]}}, modq_result};
        else if (decoded_E.keccak_op == KECCAK_READ)
            executed_E.alu_result = keccak_result;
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

    // Let older instructions retire while sending bubbles downstream during multi-cycle operations.
    assign executed_E.valid = decoded_E.valid && !stall_ex;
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
