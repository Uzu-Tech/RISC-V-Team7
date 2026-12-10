/* verilator lint_off UNUSEDSIGNAL */  // rs2[31:16]: the vector is only its low two bytes
module matvec2 (
    input  logic [31:0] rs1,
    input  logic [31:0] rs2,

    output logic [31:0] result
);

    logic signed [7:0] m00, m01, m10, m11;
    logic signed [7:0] b1, b2;
    logic signed [15:0] product00, product01, product10, product11;
    logic signed [15:0] row0, row1;

    assign m00 = $signed(rs1[7:0]);
    assign m01 = $signed(rs1[15:8]);
    assign m10 = $signed(rs1[23:16]);
    assign m11 = $signed(rs1[31:24]);

    assign b1 = $signed(rs2[7:0]);
    assign b2 = $signed(rs2[15:8]);

    assign product00 = m00 * b1;
    assign product01 = m01 * b2;
    assign product10 = m10 * b1;
    assign product11 = m11 * b2;

    assign row0 = product00 + product01;
    assign row1 = product10 + product11;
    assign result = {row1, row0};

endmodule
