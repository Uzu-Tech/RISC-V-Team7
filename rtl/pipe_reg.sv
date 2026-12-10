// One pipeline register. Clearing it inserts a bubble: valid = 0 and every enum at its
// first (do-nothing) value.
module pipe_reg #(
    parameter type T = logic
) (
    input  logic clk,
    input  logic rst,
    input  logic stall,     // Hold the current contents
    input  logic flush,     // Replace them with a bubble (wins over stall)
    input  T     d,

    output T     q
);
    always_ff @(posedge clk) begin
        if (rst || flush) q <= '0;
        else if (!stall)  q <= d;
    end

endmodule
