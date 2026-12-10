/* verilator lint_off UNUSEDSIGNAL */  // update_data: the not-taken predictor never trains
// Predicts the next fetch PC. JALs always jump (their target is known from the encoding);
// conditional branches ask the direction predictor named by BP_TYPE.
//
// To add a predictor: write bp_<name>.sv with the same ports as bp_not_taken, add a case
// below, and add <name> to BP_KINDS in CMakeLists.txt so `make ... BP=<name>` and
// `make bench-bp` know about it.
module branch_predictor
    import types::*;
#(
    parameter string BP_TYPE = "not_taken"
) (
    input  logic         clk,
    input  logic         rst,
    input  logic [31:0]  pc,
    input  instruction_t instr,
    input  logic         stall,         // Fetch holds this PC for another cycle
    input  redirect_t    redirect,      // From Execute: misprediction
    input  bp_update_t   update_data,   // From Execute: how a real branch actually went

    output bp_pred_t     pred
);
    logic        is_jal, is_call, is_ret, is_branch, branch_taken, advance;
    logic [31:0] target, ras_top;


    branch_decoder u_branch_decoder (
        .instr     (instr),
        .pc        (pc),

        .is_jal    (is_jal),
        .is_call   (is_call),
        .is_ret    (is_ret),
        .is_branch (is_branch),
        .target    (target)
    );

    // Push / pop only once per instruction, when Fetch moves past it: not again while a stall
    // holds it, and not for the instruction a redirect is throwing away.
    assign advance = !stall && !redirect.valid;

    stack u_ras (
        .clk      (clk),
        .rst      (rst),
        .push     (is_call && advance),
        .data_in  (pc + 32'd4),
        .pop      (is_ret && advance),

        .data_out (ras_top)
    );

    generate
        case (BP_TYPE)
            "not_taken": begin : g_not_taken
                bp_not_taken u_bp (
                    .clk   (clk),
                    .rst   (rst),

                    .taken (branch_taken),
                    .meta  (pred.meta)
                );
            end

            "btfn": begin : g_btfn
                bp_btfn u_bp (
                    .clk            (clk),
                    .rst            (rst),
                    .imm_signed_bit (instr[31]),

                    .taken          (branch_taken),
                    .meta           (pred.meta)
                );
            end

            "bimodal": begin : g_bimodal
                bp_bimodal u_bp (
                    .clk            (clk),
                    .rst            (rst),
                    .pred_pc        (pc),
                    .update_data    (update_data),

                    .taken          (branch_taken),
                    .meta           (pred.meta)
                );
            end

            "gshare": begin : g_gshare
                bp_gshare u_bp (
                    .clk            (clk),
                    .rst            (rst),
                    .pred_pc        (pc),
                    .update_data    (update_data),

                    .taken          (branch_taken),
                    .meta           (pred.meta)
                );
            end

            default: begin : g_unknown
                $error("branch_predictor: unknown BP_TYPE \"%s\"", BP_TYPE);
            end
        endcase
    endgenerate

    always_comb begin
        if (is_jal || (is_branch && branch_taken))
            pred.pred_pc = target;
        else if (is_ret)
            pred.pred_pc = ras_top;
        else
            pred.pred_pc = pc + 32'd4;
    end

endmodule
