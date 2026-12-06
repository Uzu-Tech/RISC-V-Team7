module mem_wb
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  writeback_data_t result_M,
    output writeback_data_t result_W
);

    always_ff @(posedge clk) begin
        if (rst) result_W <= '0;
        else     result_W <= result_M;
    end

endmodule
