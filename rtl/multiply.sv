module multiply
    import types::*;
(
    input  logic [2:0]  funct3,
    input  logic [31:0] a,
    input  logic [31:0] b,

    output logic [31:0] result
);
    logic signed [32:0] lhs, rhs;
    logic signed [63:0] product;

    // The extra bit selects signed or unsigned operands for the same multiplier.
    assign lhs = {(funct3 == FUNCT3_MULH || funct3 == FUNCT3_MULHSU) && a[31], a};
    assign rhs = {funct3 == FUNCT3_MULH && b[31], b};
    assign product = lhs * rhs;
    assign result = funct3 == FUNCT3_MUL ? product[31:0] : product[63:32];
endmodule
