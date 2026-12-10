module id_ex
    import types::*;
(
    input  logic         clk,
    input  logic         rst,
    input  logic         stall_ex, // Hold the instruction running in Execute.
    input  logic         flush_ex, // Insert a bubble instead of the decoded instruction.
    input  decode_data_t decoded_D,
    output decode_data_t decoded_E
);

    // A bubble disables writes, source operands, and PC redirects.
    localparam decode_data_t BUBBLE = '{
        pc_src: PC_PLUS4, result_src: RESULT_ALU, mem_size: BYTE, keccak_op: KECCAK_IDLE, default: '0
    };

    always_ff @(posedge clk) begin
        if (rst || flush_ex) decoded_E <= BUBBLE;
        else if (!stall_ex)  decoded_E <= decoded_D;
    end

endmodule
