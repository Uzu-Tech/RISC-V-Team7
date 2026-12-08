module mem_wb
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  writeback_data_t result_M,
    input  logic            valid_M,  // A real instruction, not a bubble.
    input  logic [31:0]     pc_M,
    output writeback_data_t result_W,
    output logic            valid_W,
    output logic [31:0]     pc_W
);

    always_ff @(posedge clk) begin
        if (rst || !valid_M) begin
            result_W <= '0;
            valid_W  <= 1'b0;
            pc_W     <= '0;
        end else begin
            result_W <= result_M;
            valid_W  <= valid_M;
            pc_W     <= pc_M;
        end
    end

endmodule
