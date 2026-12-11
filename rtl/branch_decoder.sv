/* verilator lint_off UNUSEDSIGNAL */  // funct3 and some funct7 bits are not needed here
// Finds jumps, branches, calls and returns in Fetch, and the JAL / branch target.
// Calls and returns follow the JAL / JALR hint table (ra and t0 are link registers).
module branch_decoder
    import types::*;
(
    input  instruction_t instr,
    input  logic [31:0]  pc,

    output logic         is_jal,
    output logic         is_call,
    output logic         is_ret,
    output logic         is_branch,
    output logic [31:0]  target
);
    logic [31:0] branch_imm, jal_imm;
    logic rd_link, rs1_link;
    assign rd_link  = (instr.rd  == 5'd1) || (instr.rd  == 5'd5);
    assign rs1_link = (instr.rs1 == 5'd1) || (instr.rs1 == 5'd5);

    logic is_jalr;
    assign is_jal  = (instr.opcode == OPCODE_JAL);
    assign is_jalr = (instr.opcode == OPCODE_JALR);

    // A far call (auipc ra; jalr ra, ra) is a call, not a return
    logic is_far_call;
    assign is_far_call = is_jalr && rd_link && (instr.rs1 == instr.rd);

    assign is_call = (is_jal || is_jalr) && rd_link;
    assign is_ret  = is_jalr && rs1_link && !is_far_call;

    assign is_branch  = instr.opcode == OPCODE_BRANCH;
    assign branch_imm = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};
    assign jal_imm    = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};
    assign target     = pc + (is_jal ? jal_imm : branch_imm);

endmodule
