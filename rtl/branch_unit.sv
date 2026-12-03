module branch_unit
    import types::*;
(
    input logic [31:0] rs1, rs2,
    input branch_t branch_type,
    input pc_src_t  pc_src_in,
    output pc_src_t pc_src_out
);

    logic taken;

    always_comb begin
        case (branch_type)
            BEQ:  taken = (rs1 == rs2);
            BNE:  taken = (rs1 != rs2);
            BLT:  taken = ($signed(rs1) < $signed(rs2));
            BGE:  taken = ($signed(rs1) >= $signed(rs2));
            BLTU: taken = (rs1 < rs2);
            BGEU: taken = (rs1 >= rs2);
            default: taken = 1'b0;
        endcase
    end

    always_comb begin
        if (pc_src_in == PC_BRANCH)
            pc_src_out = taken ? PC_OFFSET : PC_PLUS4;
        else
            pc_src_out = pc_src_in;
    end
    
endmodule
