module branch_unit
    import types::*;
(
    input  logic        valid,
    input  logic [31:0] pc,
    input  logic [31:0] pc_plus4,
    input  logic [31:0] rs1,
    input  logic [31:0] rs2,
    input  logic [31:0] imm,
    input  branch_t     branch_type,
    input  pc_src_t     pc_src,
    input  bp_pred_t    bp_pred,        // What Fetch guessed

    output redirect_t   redirect,       // To Fetch: the guess was wrong
    output bp_update_t  bp_update       // To the predictor: what really happened
);
    logic        eq, lt, ltu, cond, taken;
    logic [31:0] target, actual_pc;

    assign eq  = rs1 == rs2;
    assign lt  = $signed(rs1) < $signed(rs2);
    assign ltu = rs1 < rs2;

    always_comb begin
        case (branch_type)
            BEQ:     cond = eq;
            BNE:     cond = !eq;
            BLT:     cond = lt;
            BGE:     cond = !lt;
            BLTU:    cond = ltu;
            BGEU:    cond = !ltu;
            default: cond = 1'b0;
        endcase
    end

    assign taken     = pc_src == PC_OFFSET || pc_src == PC_REG || (pc_src == PC_BRANCH && cond);
    assign target    = (pc_src == PC_REG) ? (rs1 + imm) & ~32'd1 : pc + imm;
    assign actual_pc = taken ? target : pc_plus4;

    // Any difference means Fetch went the wrong way: wrong direction or wrong target.
    assign redirect = '{
        valid: valid && actual_pc != bp_pred.pred_pc,
        pc:    actual_pc
    };

    assign bp_update = '{
        valid:  valid && pc_src == PC_BRANCH,
        pc:     pc,
        taken:  taken,
        target: target,
        meta:   bp_pred.meta
    };

endmodule
