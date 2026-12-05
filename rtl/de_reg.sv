module de_reg
    import types::*;
(
    input  logic        clk,          // Rising edge captures Decode inputs.
    input  logic        rst,          // Synchronous reset inserts a bubble.
    input  logic        flush_ex,     // Inserts a bubble on the next rising edge.

    // Inputs from Decode
    input  logic [31:0]  pc_D,        // Address of the instruction in Decode.
    input  logic [31:0]  imm_D,       // Sign-extended immediate from Decode.
    input  logic [31:0]  rs1_value_D, // Value read from source register rs1.
    input  logic [31:0]  rs2_value_D, // Value read from source register rs2.
    input  logic [4:0]   rs1_D,       // Source register number for rs1.
    input  logic [4:0]   rs2_D,       // Source register number for rs2.
    input  logic [4:0]   rd_D,        // Destination register number.
    input  logic         uses_rs1_D,  // Whether this instruction reads rs1.
    input  logic         uses_rs2_D,  // Whether this instruction reads rs2.
    input  logic [2:0]   funct3_D,    // Instruction function field, used for branch comparisons.
    input  logic         reg_write_D, // Enables writing the result to the register file.
    input  logic [3:0]   alu_ctrl_D,  // Selects the ALU operation.
    input  logic         alu_src_D,   // Selects the immediate as the second ALU operand when high.
    input  pc_src_t      pc_src_D,    // Selects the instruction's next-PC behavior.
    input  result_src_t  result_src_D, // Selects which result is written back.
    input  logic         mem_write_D, // Enables a write to data memory.
    input  mem_size_t    mem_size_D,  // Selects a byte, halfword, or word memory access.
    input  logic         mem_signed_D, // Selects sign extension for a narrow load when high.

    // Outputs to Execute
    output logic [31:0]  pc_E,        // Saved instruction address for branch and jump targets.
    output logic [31:0]  imm_E,       // Saved immediate for the ALU and branch unit.
    output logic [31:0]  rs1_value_E, // Saved rs1 value for Execute.
    output logic [31:0]  rs2_value_E, // Saved rs2 value for Execute or a later store.
    output logic [4:0]   rs1_E,       // Saved rs1 register number for forwarding.
    output logic [4:0]   rs2_E,       // Saved rs2 register number for forwarding.
    output logic [4:0]   rd_E,        // Saved destination register number for hazards and write-back.
    output logic         uses_rs1_E,  // Tells forwarding whether Execute uses rs1.
    output logic         uses_rs2_E,  // Tells forwarding whether Execute uses rs2.
    output logic [2:0]   funct3_E,    // Saved function field for the branch comparison.
    output logic         reg_write_E, // Saved register-file write enable for Write Back.
    output logic [3:0]   alu_ctrl_E,  // Saved operation selector for the ALU.
    output logic         alu_src_E,   // Selects the immediate or rs2 for the second ALU operand.
    output pc_src_t      pc_src_E,    // Saved next-PC selector for the branch unit.
    output result_src_t  result_src_E, // Saved result selector for hazard detection and Write Back.
    output logic         mem_write_E, // Saved data-memory write enable for Memory.
    output mem_size_t    mem_size_E,  // Saved memory access size for Memory.
    output logic         mem_signed_E // Saved load sign-extension control for Memory.
);

    always_ff @(posedge clk) begin
        if (rst || flush_ex) begin
            // Insert a bubble with writes disabled and no PC redirect.
            pc_E         <= '0;
            imm_E        <= '0;
            rs1_value_E  <= '0;
            rs2_value_E  <= '0;
            rs1_E        <= '0;
            rs2_E        <= '0;
            rd_E         <= '0;
            uses_rs1_E   <= 1'b0;
            uses_rs2_E   <= 1'b0;
            funct3_E     <= '0;
            reg_write_E  <= 1'b0;
            alu_ctrl_E   <= ALU_ADD;
            alu_src_E    <= 1'b0;
            pc_src_E     <= PC_PLUS4;
            result_src_E <= RESULT_ALU;
            mem_write_E  <= 1'b0;
            mem_size_E   <= BYTE;
            mem_signed_E <= 1'b0;
        end else begin
            pc_E         <= pc_D;
            imm_E        <= imm_D;
            rs1_value_E  <= rs1_value_D;
            rs2_value_E  <= rs2_value_D;
            rs1_E        <= rs1_D;
            rs2_E        <= rs2_D;
            rd_E         <= rd_D;
            uses_rs1_E   <= uses_rs1_D;
            uses_rs2_E   <= uses_rs2_D;
            funct3_E     <= funct3_D;
            reg_write_E  <= reg_write_D;
            alu_ctrl_E   <= alu_ctrl_D;
            alu_src_E    <= alu_src_D;
            pc_src_E     <= pc_src_D;
            result_src_E <= result_src_D;
            mem_write_E  <= mem_write_D;
            mem_size_E   <= mem_size_D;
            mem_signed_E <= mem_signed_D;
        end
    end

endmodule
