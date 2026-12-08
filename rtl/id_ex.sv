module id_ex
    import types::*;
(
    input  logic         clk,
    input  logic         rst,
    input  logic         memory_wait,
    input  writeback_data_t result_W,
    input  logic         flush_ex, // Insert a bubble instead of the decoded instruction.
    input  decode_data_t decoded_D,
    output decode_data_t decoded_E
);

    // A bubble disables writes, source operands, and PC redirects.
    localparam decode_data_t BUBBLE = '{
        pc_src: PC_PLUS4, result_src: RESULT_ALU, mem_size: BYTE, default: '0
    };

    always_ff @(posedge clk) begin
        if (rst) begin
            decoded_E <= BUBBLE;
        end else if (memory_wait) begin
            // Write Back drains during a miss. Keep its value if Execute needs it on resume.
            if (result_W.reg_write && result_W.rd != 0) begin
                if (result_W.rd == decoded_E.rs1) decoded_E.rs1_value <= result_W.value;
                if (result_W.rd == decoded_E.rs2) decoded_E.rs2_value <= result_W.value;
            end
        end else if (flush_ex) begin
            decoded_E <= BUBBLE;
        end else begin
            decoded_E <= decoded_D;
        end
    end

endmodule
