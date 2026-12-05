module branch_unit
    import types::*;
(
    input  logic [31:0] pc, rs1, rs2, imm,
    input  branch_t     branch_type,
    input  pc_src_t     pc_src,
    output logic        redirect,
    output logic [31:0] redirect_pc
);

    logic taken;

    always_comb begin
        unique case (branch_type)
            BEQ:  taken = (rs1 == rs2);
            BNE:  taken = (rs1 != rs2);
            BLT:  taken = ($signed(rs1) <  $signed(rs2));
            BGE:  taken = ($signed(rs1) >= $signed(rs2));
            BLTU: taken = (rs1 <  rs2);
            BGEU: taken = (rs1 >= rs2);
            default: taken = 1'b0;
        endcase
    end

    assign redirect = ((pc_src == PC_BRANCH) && taken)
                   || (pc_src == PC_OFFSET)
                   || (pc_src == PC_REG);
    always_comb begin
        if (pc_src == PC_REG)   redirect_pc = (rs1 + imm) & ~32'd1;
        else                    redirect_pc = pc + imm;
    end

endmodule
