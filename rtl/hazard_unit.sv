/* verilator lint_off UNUSEDSIGNAL */  // Only the fields of decoded_D / decoded_E / redirect that matter are read
module hazard_unit
    import types::*;
(
    input  decode_data_t decoded_D,     // Instruction in Decode
    input  decode_data_t decoded_E,     // Instruction in Execute
    input  redirect_t    redirect,      // Execute found a misprediction

    output logic         stall_if,
    output logic         stall_id,
    output logic         flush_id,
    output logic         flush_ex,
    output logic         load_use       // For the perf counter
);
    logic load_in_ex;

    // Does this source register read the register a load is about to write?
    function automatic logic waits_for(src_reg_t src, logic [4:0] load_rd);
        return src.used && src.addr == load_rd;
    endfunction

    assign load_in_ex = decoded_E.valid
                     && decoded_E.wb.result_src == RESULT_MEM
                     && decoded_E.wb.rd != 5'd0;

    // A redirect wins: there is no point stalling an instruction that is being thrown away.
    assign load_use = load_in_ex && decoded_D.valid && !redirect.valid
                   && (waits_for(decoded_D.rs1, decoded_E.wb.rd)
                    || waits_for(decoded_D.rs2, decoded_E.wb.rd));

    // Load-use: hold Fetch and Decode, send a bubble into Execute.
    // Mispredict: the instructions in Decode and Execute's input are on the wrong path.
    assign stall_if = load_use;
    assign stall_id = load_use;
    assign flush_id = redirect.valid;
    assign flush_ex = load_use || redirect.valid;

endmodule
