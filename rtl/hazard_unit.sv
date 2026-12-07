module hazard_unit
    import types::*;
(
    input logic [4:0]   rs1_if_id,
    input logic [4:0]   rs2_if_id,
    input logic [4:0]   rsd_id_ex,

    input result_src_t  result_src,     // To check for load use hazard
    input logic         branch_mispredict,    // Calculated from branch unit

    output logic        stall_if,
    output logic        stall_id,
    output logic        flush_id,
    output logic        flush_ex,

    output logic        load_use // for perf counter
);

    assign load_use = (
        result_src == RESULT_MEM
        && (rsd_id_ex != '0)
        && (rs1_if_id == rsd_id_ex || rs2_if_id == rsd_id_ex)
        && ~branch_mispredict
    );

    assign stall_id = load_use;
    assign stall_if = load_use;
    assign flush_id = branch_mispredict;
    assign flush_ex = load_use | branch_mispredict;
endmodule
