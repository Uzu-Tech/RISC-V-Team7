/* verilator lint_off UNUSEDSIGNAL */  // Only rd, reg_write and value of the results are read
module forwarding_unit
    import types::*;
(
    input  src_reg_t        rs1,
    input  src_reg_t        rs2,
    input  writeback_data_t wb_data_M,      // Newer result, in Memory
    input  writeback_data_t wb_data_W,      // Older result, in Write Back

    output logic [31:0]     rs1_value,
    output logic [31:0]     rs2_value
);
    // Pick the newest value of one source register. Unused sources are left as read:
    // nothing looks at their value.
    function automatic logic [31:0] forward(src_reg_t src);
        if (!src.used)                       return src.value;
        if (writes_reg(wb_data_M, src.addr)) return wb_data_M.value;
        if (writes_reg(wb_data_W, src.addr)) return wb_data_W.value;
        return src.value;
    endfunction

    assign rs1_value = forward(rs1);
    assign rs2_value = forward(rs2);

endmodule
