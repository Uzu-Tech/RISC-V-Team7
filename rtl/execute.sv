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
    logic [31:0] multiply_out, divide_out, keccak_out, gprod2_out, matvec2_out, ex_out;
    logic [15:0] modq_out;
    logic        is_divide, divide_busy, divide_done, divide_ready, keccak_busy;
    logic        fault;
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

    // A divide takes 33 cycles (1 to divide by zero) and holds Execute until it is done. If
    // Memory is still holding Execute then, divide_ready keeps the result until Execute moves on.
    assign is_divide   = decoded_data.ex.muldiv_op inside {FUNCT3_DIV, FUNCT3_DIVU,
                                                           FUNCT3_REM, FUNCT3_REMU};
    assign divide_busy = decoded_data.valid && decoded_data.ex.muldiv && is_divide
                         && !divide_done && !divide_ready;

    always_ff @(posedge clk) begin
        if (rst) divide_ready <= 1'b0;
        else     divide_ready <= (divide_done || divide_ready) && mem_wait;
    end

    divide u_divide (
        .clk    (clk),
        .rst    (rst),
        .start  (divide_busy),
        .funct3 (decoded_data.ex.muldiv_op),
        .a      (rs1_value),
        .b      (rs2_value),

        .done   (divide_done),
        .result (divide_out)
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
        .stall      (keccak_busy)
    );

    assign busy = divide_busy || keccak_busy;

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
        if (decoded_data.ex.muldiv)                        ex_out = is_divide ? divide_out : multiply_out;
        else if (decoded_data.ex.ga_op == GA_GPROD2)       ex_out = gprod2_out;
        else if (decoded_data.ex.ga_op == GA_MATVEC2)      ex_out = matvec2_out;
        else if (decoded_data.ex.modmulq)                  ex_out = {{16{modq_out[15]}}, modq_out};
        else if (decoded_data.ex.keccak_op == KECCAK_READ) ex_out = keccak_out;
        else if (decoded_data.ex.read_mcause)              ex_out = mcause;
        else                                               ex_out = alu_out;
    end

    // ----- Exception handling (Pranav) -----

    exception_unit u_exception_unit (
        .clk      (clk),
        .rst      (rst),
        .valid    (decoded_data.valid && !mem_wait),
        .illegal  (decoded_data.ex.illegal),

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
        // Bubbles go on while a divide or permutation runs. A fault skips just this instruction.
        valid:      decoded_data.valid && !busy && !fault,
        pc:         decoded_data.pc,
        result:     result,
        store_data: rs2_value,
        mem:        decoded_data.mem,
        wb:         decoded_data.wb
    };

endmodule
