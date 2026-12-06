module writeback
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  writeback_data_t result_W,
    input  logic [4:0]      rs1_D,
    input  logic [4:0]      rs2_D,
    output logic [31:0]     rs1_read_D,
    output logic [31:0]     rs2_read_D,
    output logic [31:0]     a0          // x10, for the top-level a0 output
);

    // Write Back owns the write port. Decode uses the two read ports.
    regfile u_regfile (
        .clk        (clk),
        .read_addr1 (rs1_D),
        .read_addr2 (rs2_D),
        .write_addr (result_W.rd),
        .write_en   (result_W.reg_write && !rst),
        .write_data (result_W.value),
        .read_data1 (rs1_read_D),
        .read_data2 (rs2_read_D),
        .a0         (a0)
    );

endmodule
