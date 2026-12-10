/* verilator lint_off UNUSEDSIGNAL */
module bp_btfn
    import types::*;
(
    input  logic                 clk,
    input  logic                 rst,
    input  logic                 imm_signed_bit,

    output logic                 taken,
    output logic [BP_META_W-1:0] meta
);
    assign taken = imm_signed_bit; // Negative means backwards
    assign meta  = '0;
    
endmodule
