/* verilator lint_off UNUSEDSIGNAL */  // The counters are only read by the testbenches
module perf_counter (
    input logic clk, 
    input logic rst,
    input logic retired_instr,
    input logic branch_instr,
    input logic mispredict,
    input logic load_use_stall
);
    logic [31:0] cycles             /*verilator public_flat_rd*/;
    logic [31:0] instrs_retired     /*verilator public_flat_rd*/;
    logic [31:0] branches           /*verilator public_flat_rd*/;
    logic [31:0] mispredicts        /*verilator public_flat_rd*/;
    logic [31:0] stalls             /*verilator public_flat_rd*/;     

    always_ff @(posedge clk) begin
        if (rst) begin
            cycles          <= '0;
            instrs_retired  <= '0;
            branches        <= '0;
            mispredicts     <= '0;
            stalls          <= '0;
        end else begin
            cycles          <= cycles + 1;
            if (retired_instr)  instrs_retired <= instrs_retired + 1;
            if (branch_instr)   branches       <= branches + 1;
            if (mispredict)     mispredicts    <= mispredicts + 1;
            if (load_use_stall) stalls         <= stalls + 1;
        end
    end
    
endmodule
