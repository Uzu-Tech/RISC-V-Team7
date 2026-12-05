module fd_reg
    import types::*;
(
    input  logic        clk,
    input  logic        rst,
    input  logic        stall_id, // Hold the instruction already in Decode.
    input  logic        flush_id, // Discard the instruction entering Decode.
    input  logic [31:0] instr_F,
    input  logic [31:0] pc_F,
    output logic [31:0] instr_D,
    output logic [31:0] pc_D
);

    always_ff @(posedge clk) begin
        if (rst || flush_id) begin
            instr_D <= NO_OP;
            pc_D    <= '0;
        end else if (!stall_id) begin
            instr_D <= instr_F;
            pc_D    <= pc_F;
        end
    end

endmodule
