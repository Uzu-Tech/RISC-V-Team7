module fetch_stage (
    input  logic        clk,
    input  logic        rst,
    input  logic        stall_if,
    input  logic        redirect,
    input  logic [31:0] redirect_pc,
    output logic [31:0] pc_F,
    output logic [31:0] instr_F
);
    logic [31:0] next_pc;

    always_comb begin
        if (redirect)      next_pc = redirect_pc;
        else if (stall_if) next_pc = pc_F;
        else               next_pc = pc_F + 32'd4;
    end

    pcreg u_pcreg (
        .clk     (clk),
        .rst     (rst),
        .next_pc (next_pc),
        .pc      (pc_F)
    );

    instr_mem u_instr_mem (
        .addr  (pc_F),
        .instr (instr_F)
    );

endmodule
