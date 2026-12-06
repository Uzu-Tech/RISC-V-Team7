module ex_mem
    import types::*;
(
    input  logic          clk,
    input  logic          rst,
    input  execute_data_t executed_E,
    output execute_data_t executed_M
);

    // Clear both write enables on reset.
    localparam execute_data_t BUBBLE = '{
        result_src: RESULT_ALU, mem_size: BYTE, default: '0
    };

    always_ff @(posedge clk) begin
        if (rst) executed_M <= BUBBLE;
        else     executed_M <= executed_E;
    end

endmodule
