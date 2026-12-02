module pctop
    import types::*;
(
    input logic         rst, clk,
    input pc_src_t      pc_src,
    input logic [31:0]  imm, alu_out,
    output logic [31:0] pc, pc_plus4
);
    logic [31:0] next_PC;

    assign pc_plus4 = pc + 4;

    always_comb begin
        case (pc_src)
            PC_OFFSET: next_PC = imm + pc;
            PC_REG: next_PC = {alu_out[31:1], 1'b0}; // JALR requires bit 0 to be clear
            default: next_PC = pc_plus4;
        endcase
    end

    pcreg pcreg_1 (
        .clk (clk),
        .rst (rst),
        .next_pc (next_PC),
        .pc (pc)
    );

endmodule

