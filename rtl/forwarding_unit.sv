
module forwarding_unit (
    // Current instruction in EX stage
    input  logic [4:0] rs1_ex,
    input  logic [4:0] rs2_ex,
    input  logic       uses_rs1_ex,
    input  logic       uses_rs2_ex,

    // Previous instruction in MEM stage
    input  logic [4:0] rd_mem,
    input  logic       reg_write_mem,
    input  logic       mem_result_ready,

    // Older instruction in WB stage
    input  logic [4:0] rd_wb,
    input  logic       reg_write_wb,

    // Forwarding mux selectors
    output logic [1:0] forward_a,
    output logic [1:0] forward_b
);

    logic match_mem_rs1, match_mem_rs2;
    logic match_wb_rs1,  match_wb_rs2;

    // EX/MEM dependencies
    assign match_mem_rs1 =
        uses_rs1_ex &&
        reg_write_mem &&
        (rd_mem != 5'd0) &&
        (rd_mem == rs1_ex);

    assign match_mem_rs2 =
        uses_rs2_ex &&
        reg_write_mem &&
        (rd_mem != 5'd0) &&
        (rd_mem == rs2_ex);

    // MEM/WB dependencies
    assign match_wb_rs1 =
        uses_rs1_ex &&
        reg_write_wb &&
        (rd_wb != 5'd0) &&
        (rd_wb == rs1_ex);

    assign match_wb_rs2 =
        uses_rs2_ex &&
        reg_write_wb &&
        (rd_wb != 5'd0) &&
        (rd_wb == rs2_ex);

    // Newer EX/MEM instruction takes priority.
    // An unready load must not be replaced by an older WB value;
    // the hazard unit must stall the dependent instruction.
    always_comb begin
        forward_a = 2'b00;
        forward_b = 2'b00;

        if (match_mem_rs1) begin
            if (mem_result_ready)
                forward_a = 2'b10;
        end
        else if (match_wb_rs1) begin
            forward_a = 2'b01;
        end

        if (match_mem_rs2) begin
            if (mem_result_ready)
                forward_b = 2'b10;
        end
        else if (match_wb_rs2) begin
            forward_b = 2'b01;
        end
    end

endmodule
