module alu
    import types::*;
(
    input  logic [3:0]  ALU_Ctrl, // {alt, funct3}, see types.sv
    input  logic [31:0] ALU_op1,
    input  logic [31:0] ALU_op2,

    output logic [31:0] ALU_out
);

    logic [4:0] shamt; // bottom 5 bits are the actual shift amount in RV32I
    assign shamt = ALU_op2[4:0];

    always_comb begin
        case (alu_ctrl_t'(ALU_Ctrl))
            ALU_ADD:    ALU_out = ALU_op1 + ALU_op2;
            ALU_SUB:    ALU_out = ALU_op1 - ALU_op2;
            ALU_SLL:    ALU_out = ALU_op1 << shamt;
            ALU_SLT:    ALU_out = {31'b0, $signed(ALU_op1) < $signed(ALU_op2)};
            ALU_SLTU:   ALU_out = {31'b0, ALU_op1 < ALU_op2};
            ALU_XOR:    ALU_out = ALU_op1 ^ ALU_op2;
            ALU_SRL:    ALU_out = ALU_op1 >> shamt;
            ALU_SRA:    ALU_out = $signed(ALU_op1) >>> shamt;
            ALU_OR:     ALU_out = ALU_op1 | ALU_op2;
            ALU_AND:    ALU_out = ALU_op1 & ALU_op2;
            default:    ALU_out = '0;
        endcase
    end

endmodule
