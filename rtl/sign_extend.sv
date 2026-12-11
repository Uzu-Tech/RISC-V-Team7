/* verilator lint_off UNUSEDSIGNAL */  // Opcode bits are not part of any immediate
module sign_extend
    import types::*;
(
    input  logic [31:0] curr_instr,
    input  imm_type_t imm_src,

    output logic [31:0] sign_extended_imm
);

always_comb begin
    case (imm_src)
        IMM_I: begin
            sign_extended_imm = {{20{curr_instr[31]}}, curr_instr[31:20]};
        end
        IMM_B: begin // imm[12|11|10:5|4:1] = instr[31|7|30:25|11:8]
            sign_extended_imm = {{19{curr_instr[31]}}, curr_instr[31], curr_instr[7], curr_instr[30:25], curr_instr[11:8], 1'b0};
        end
        IMM_S: begin
            sign_extended_imm = {{20{curr_instr[31]}}, curr_instr[31:25], curr_instr[11:7]};
        end
        
        IMM_U: begin
            sign_extended_imm = {curr_instr[31:12], 12'b0};
        end

        IMM_J: begin
            sign_extended_imm = {{11{curr_instr[31]}},
                                curr_instr[31],
                                curr_instr[19:12],
                                curr_instr[20],
                                curr_instr[30:21],
                                1'b0};
        end

        default: begin
            sign_extended_imm = 32'b0;
        end
    endcase
end


endmodule
