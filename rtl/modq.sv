module modq (
    input  logic signed [15:0] a,
    input  logic signed [15:0] b,

    output logic signed [15:0] result
);
    localparam logic signed [31:0] Q    = 32'sd3329;
    localparam logic signed [15:0] QINV = -16'sd3327; // Inverse of Q modulo 2^16

    logic signed [31:0] product;
    logic signed [15:0] factor;
    logic signed [31:0] corrected;

    // Use the low 16 bits of the product to choose a multiple of Q to subtract.
    // The 16-bit factor makes the corrected product divisible by 2^16.
    assign product   = a * b;
    assign factor    = $signed(product[15:0]) * QINV;
    assign corrected = product - Q * factor;
    assign result    = 16'(corrected >>> 16);
endmodule
