/* verilator lint_off UNUSEDSIGNAL */  // clk and rst: stateless, but every predictor has the same ports
// Static predictor: conditional branches are never taken.
module bp_not_taken
    import types::*;
(
    input  logic                 clk,
    input  logic                 rst,

    output logic                 taken,
    output logic [BP_META_W-1:0] meta
);
    assign taken = 1'b0;
    assign meta  = '0;

endmodule
