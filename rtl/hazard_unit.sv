module hazard_unit 
    import types::*
(
    input logic         rs1_if_id,
    input logic         rs2_if_id,
    input logic         rsd_id_ex,

    input result_src_t  result_src,     // To check for load use hazard
    input logic         branch_mispredict,    // Calculated from branch unit

    output logic        stall_if,
    output logic        stall_id,
    output logic        flush_id,
    output logic        flush_ex,
);

    assign load_use = (
        result_src == RESULT_MEM 
        && (rsd_id_ex != '0) 
        && (rs1_if_id == rsd_id_ex || rs2_if_id == rsd_id_ex)
    );

    assign stall_if = load_use & ~branch_mispredict;
    assign stall_if = load_use & ~branch_mispredict;
    assign flush_id = branch_mispredict;
    assign flush_ex = load_use | branch_mispredict;
    
endmodule