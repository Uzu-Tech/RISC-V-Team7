module execute
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  decode_data_t    decoded_data,
    input  logic            mem_wait,       // Memory is holding Execute: take effect later
    input  writeback_data_t wb_data_M,      // For forwarding
    input  writeback_data_t wb_data_W,

    output execute_data_t   executed_data,
    output redirect_t       redirect,
    output bp_update_t      bp_update,
    output logic            busy            // A multi-cycle operation needs more cycles
);
    logic [31:0] pc_plus4, rs1_value, rs2_value, alu_b, alu_out, result;
    logic [31:0] multiply_out, keccak_out, gprod2_out, matvec2_out, ex_out;
    logic [15:0] modq_out;
    logic        overflow, fault;
    logic [31:0] mcause;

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

    // ----- Post-quantum extension (Ivan) -----

    multiply u_multiply (
        .funct3 (decoded_data.ex.muldiv_op),
        .a      (rs1_value),
        .b      (rs2_value),

        .result (multiply_out)
    );

    modq u_modq (
        .a      (rs1_value[15:0]),
        .b      (rs2_value[15:0]),

        .result (modq_out)
    );

    // A Keccak operation only acts in the cycle Execute moves on, so a held one runs once.
    keccak u_keccak (
        .clk        (clk),
        .rst        (rst),
        .valid      (decoded_data.valid && !mem_wait),
        .op         (decoded_data.ex.keccak_op),
        .index      (rs1_value),
        .write_word (rs2_value),

        .read_word  (keccak_out),
        .stall      (busy)
    );

    // ----- Geometric algebra / matrix extension (Pranav, Ivan) -----

    gprod2 u_gprod2 (
        .rs1    (rs1_value[15:0]),
        .rs2    (rs2_value[15:0]),

        .result (gprod2_out)
    );

    matvec2 u_matvec2 (
        .rs1    (rs1_value),
        .rs2    (rs2_value),

        .result (matvec2_out)
    );

    always_comb begin
        if (decoded_data.ex.muldiv)                        ex_out = multiply_out;
        else if (decoded_data.ex.ga_op == GA_GPROD2)       ex_out = gprod2_out;
        else if (decoded_data.ex.ga_op == GA_MATVEC2)      ex_out = matvec2_out;
        else if (decoded_data.ex.modmulq)                  ex_out = {{16{modq_out[15]}}, modq_out};
        else if (decoded_data.ex.keccak_op == KECCAK_READ) ex_out = keccak_out;
        else if (decoded_data.ex.read_mcause)              ex_out = mcause;
        else                                               ex_out = alu_out;
    end

    // ----- Exception handling (Pranav) -----

    // Addition overflows for equal operand signs, subtraction for opposite signs.
    // Either way the wrapped result has the opposite sign to the first operand.
    always_comb begin
        overflow = 1'b0;
        if (decoded_data.ex.check_overflow && alu_out[31] != rs1_value[31]) begin
            if (decoded_data.ex.alu_ctrl == ALU_SUB) overflow = rs1_value[31] != alu_b[31];
            else                                     overflow = rs1_value[31] == alu_b[31];
        end
    end

    exception_unit u_exception_unit (
        .clk      (clk),
        .rst      (rst),
        .valid    (decoded_data.valid && !mem_wait),
        .illegal  (decoded_data.ex.illegal),
        .overflow (overflow),

        .fault    (fault),
        .mcause   (mcause)
    );

    branch_unit u_branch_unit (
        .valid       (decoded_data.valid && !mem_wait),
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
            default:       result = ex_out;     // ALU ops, and the address for loads/stores.
        endcase
    end

    assign executed_data = '{
        // Bubbles go on while a permutation runs. A fault skips just this instruction.
        valid:      decoded_data.valid && !busy && !fault,
        pc:         decoded_data.pc,
        result:     result,
        store_data: rs2_value,
        mem:        decoded_data.mem,
        wb:         decoded_data.wb
    };

endmodule
