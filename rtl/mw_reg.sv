module mw_reg (
    input  logic        clk,                // Rising edge captures the Memory inputs.
    input  logic        rst,                // Synchronous reset disables write-back.

    // Inputs from Memory
    input  logic [31:0] writeback_value_M,  // Value selected by the result mux.
    input  logic [4:0]  rd_M,               // Destination register number.
    input  logic        reg_write_M,        // Whether the instruction writes a register.

    // Outputs to Write Back
    output logic [31:0] writeback_value_W,  // Value sent to the register file.
    output logic [4:0]  rd_W,               // Register number to update.
    output logic        reg_write_W         // Enables the register-file write.
);

    always_ff @(posedge clk) begin
        if (rst) begin
            writeback_value_W <= '0;
            rd_W              <= '0;
            reg_write_W       <= 1'b0;
        end else begin
            writeback_value_W <= writeback_value_M;
            rd_W              <= rd_M;
            reg_write_W       <= reg_write_M;
        end
    end

endmodule
