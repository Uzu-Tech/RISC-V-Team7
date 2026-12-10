module fetch
    import types::*;
#(
    parameter string BP_TYPE = "not_taken"
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        stall_if,
    input  redirect_t   redirect,     // From Execute: restart at the correct PC.
    input  bp_update_t  bp_update,    // From Execute: train the predictor.

    output fetch_data_t fetch_data
);
    logic [31:0] pc, next_pc;
    instruction_t instr;
    bp_pred_t     bp_pred;

    // Redirect on a misprediction, hold on a stall, otherwise follow the prediction.
    always_comb begin
        if (redirect.valid) next_pc = redirect.pc;
        else if (stall_if)  next_pc = pc;
        else                next_pc = bp_pred.pred_pc;
    end

    pcreg u_pcreg (
        .clk     (clk),
        .rst     (rst),
        .next_pc (next_pc),

        .pc      (pc)
    );

    instr_mem u_instr_mem (
        .addr  (pc),

        .instr (instr)
    );

    branch_predictor #(.BP_TYPE(BP_TYPE)) u_branch_predictor (
        .clk         (clk),
        .rst         (rst),
        .pc          (pc),
        .instr       (instr),
        .stall       (stall_if),
        .redirect    (redirect),
        .update_data (bp_update),

        .pred        (bp_pred)
    );

    assign fetch_data = '{
        valid:   1'b1,
        instr:   instr,
        pc:      pc,
        bp_pred: bp_pred
    };

endmodule
