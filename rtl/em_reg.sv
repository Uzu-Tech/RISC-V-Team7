module em_reg
    import types::*;
(
    input  logic         clk,            // Rising edge captures the Execute inputs.
    input  logic         rst,            // Synchronous reset inserts a bubble.

    // Inputs from Execute
    input  logic [31:0]  alu_result_E,   // Arithmetic result or memory address.
    input  logic [31:0]  store_data_E,   // Source register value for a store.
    input  logic [31:0]  pc_E,           // Instruction address for PC-based write-back values.
    input  logic [31:0]  imm_E,          // Immediate for immediate or PC-relative results.
    input  logic [4:0]   rd_E,           // Destination register number.
    input  logic         mem_write_E,    // Enables a data-memory write.
    input  mem_size_t    mem_size_E,     // Selects byte, halfword, or word access.
    input  logic         mem_signed_E,   // Selects sign extension for a narrow load when high.
    input  logic         reg_write_E,    // Enables a register-file write in Write Back.
    input  result_src_t  result_src_E,   // Selects the value to write back.

    // Saved outputs for Memory and later Write Back
    output logic [31:0]  alu_result_M,   // ALU result and address for a load or store.
    output logic [31:0]  store_data_M,   // Value for the load/store unit to write.
    output logic [31:0]  pc_M,           // Saved address for PC-based write-back values.
    output logic [31:0]  imm_M,          // Saved immediate for write-back values.
    output logic [4:0]   rd_M,           // Saved destination for forwarding and Write Back.
    output logic         mem_write_M,    // Enables the store in Memory.
    output mem_size_t    mem_size_M,     // Memory access width for the load/store unit.
    output logic         mem_signed_M,   // Load sign control for the load/store unit.
    output logic         reg_write_M,    // Saved register write enable for forwarding and Write Back.
    output result_src_t  result_src_M    // Saved result selector for forwarding and Write Back.
);

    always_ff @(posedge clk) begin
        if (rst) begin
            // Clear both write enables so the empty slot has no side effects.
            alu_result_M <= '0;
            store_data_M <= '0;
            pc_M         <= '0;
            imm_M        <= '0;
            rd_M         <= '0;
            mem_write_M  <= 1'b0;
            mem_size_M   <= BYTE;
            mem_signed_M <= 1'b0;
            reg_write_M  <= 1'b0;
            result_src_M <= RESULT_ALU;
        end else begin
            alu_result_M <= alu_result_E;
            store_data_M <= store_data_E;
            pc_M         <= pc_E;
            imm_M        <= imm_E;
            rd_M         <= rd_E;
            mem_write_M  <= mem_write_E;
            mem_size_M   <= mem_size_E;
            mem_signed_M <= mem_signed_E;
            reg_write_M  <= reg_write_E;
            result_src_M <= result_src_E;
        end
    end

endmodule
