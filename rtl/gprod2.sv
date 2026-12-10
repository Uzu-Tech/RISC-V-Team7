// 2D geometric product. Each vector packs x in bits [7:0] and y in [15:8].
module gprod2 (
    input  logic [15:0] rs1,
    input  logic [15:0] rs2,

    output logic [31:0] result
);
    logic signed [7:0] rs1_x, rs1_y, rs2_x, rs2_y;
    logic signed [15:0] xx, yy, xy, yx;
    logic signed [15:0] dot, wedge;

    assign rs1_x = $signed(rs1[7:0]);
    assign rs1_y = $signed(rs1[15:8]);
    assign rs2_x = $signed(rs2[7:0]);
    assign rs2_y = $signed(rs2[15:8]);

    assign xx = rs1_x * rs2_x;
    assign yy = rs1_y * rs2_y;
    assign xy = rs1_x * rs2_y;
    assign yx = rs1_y * rs2_x;

    // For components in [-127, 127], dot and wedge each fit in 16 signed bits.
    assign dot    = xx + yy;
    assign wedge  = xy - yx;
    assign result = {wedge, dot};
endmodule
