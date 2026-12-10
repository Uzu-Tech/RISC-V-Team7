module exception_unit (
    input  logic        clk,
    input  logic        rst,
    input  logic        valid,
    input  logic        illegal,
    input  logic        overflow,

    output logic        fault,
    output logic [31:0] mcause
);
    localparam logic [31:0] CAUSE_ILLEGAL  = 32'd2;
    localparam logic [31:0] CAUSE_OVERFLOW = 32'd24; // Custom signed overflow.

    assign fault = valid && !rst && (illegal || overflow);

    always_ff @(posedge clk) begin
        if (rst)        mcause <= 32'd0;
        else if (fault) mcause <= illegal ? CAUSE_ILLEGAL : CAUSE_OVERFLOW;
    end
endmodule
