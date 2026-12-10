module exception_unit (
    input  logic        clk,
    input  logic        rst,
    input  logic        valid,
    input  logic        illegal,

    output logic        fault,
    output logic [31:0] mcause
);
    localparam logic [31:0] CAUSE_ILLEGAL = 32'd2;

    assign fault = valid && !rst && illegal;

    always_ff @(posedge clk) begin
        if (rst)        mcause <= 32'd0;
        else if (fault) mcause <= CAUSE_ILLEGAL;
    end
endmodule
