module top
    import types::*;
(
    input   logic clk,
    input   logic rst,
);

    typedef struct packed {
        logic [6:0]  funct7;
        logic [4:0]  rs2;
        logic [4:0]  rs1;
        logic [2:0]  funct3;
        logic [4:0]  rd;
        logic [6:0]  opcode;
    } instruction_t;

    logic [31:0] PC /*verilator public_flat_rd*/;
    logic [31:0] PCPlus4;
    logic [31:0] PCPlusImm;
    logic [31:0] nextPC;
    pc_src_t PCsrc;
    pc_src_t decodedPCsrc;

    instruction_t instr;
    logic [31:0] ImmOp;
    logic [31:0] ALUout;
    logic [31:0] gprodResult, matvecResult;

    logic [31:0]   ALUop1;
    logic [31:0]   regOp2;
    logic [31:0]   ALUop2;
    
    logic             RegWrite;
    logic [3:0]       ALUctrl;
    logic             ALUsrc;
    imm_type_t        ImmSrc;
    result_src_t      ResultSrc;
    logic             MemWrite;
    mem_size_t        MemSize;
    logic             MemSigned;

    logic [31:0] memReadData;
    logic [31:0] memWriteData;
    logic [3:0]  memByteEnable;
    logic [31:0] loadData;
    logic [31:0] writebackData;

    assign PCPlus4 = PC + 32'd4;
    assign PCPlusImm = PC + ImmOp;

    always_comb begin
        case (PCsrc)
            PC_OFFSET: nextPC = PCPlusImm;
            PC_REG:    nextPC = {ALUout[31:1], 1'b0};
            default:   nextPC = PCPlus4;
        endcase
    end

    pcreg u_pcreg (
        .clk      (clk),
        .rst      (rst),
        .next_pc  (nextPC),
        .pc       (PC)
    );

    instr_mem u_instr_mem(
        .addr (PC),
        .instr (instr)
    );

    control_unit u_control_unit(
        .opcode (instr.opcode),
        .funct3 (instr.funct3),
        .funct7 (instr.funct7),
        .reg_write(RegWrite),
        .alu_src(ALUsrc),
        .alu_ctrl(ALUctrl),
        .imm_src(ImmSrc),
        .pc_src(decodedPCsrc),
        .result_src(ResultSrc),
        .mem_write(MemWrite),
        .mem_size(MemSize),
        .mem_signed(MemSigned)
    );

    branch_unit u_branch_unit (
        .rs1         (ALUop1),
        .rs2         (regOp2),
        .branch_type (branch_t'(instr.funct3)),
        .pc_src_in   (decodedPCsrc),
        .pc_src_out  (PCsrc)
    );

    sign_extend u_sign_ext (
        .curr_instr(instr),
        .imm_src(ImmSrc),
        .sign_extended_imm(ImmOp)
    );

    regfile u_regfile (
        .clk(clk),
        .read_addr1(instr.rs1),
        .read_addr2(instr.rs2),
        .write_addr(instr.rd),
        .write_en(RegWrite),
        .write_data(writebackData),
        .read_data1(ALUop1),
        .read_data2(regOp2)
    );

    assign ALUop2 = ALUsrc ? ImmOp : regOp2;

    alu u_alu(
        .ALU_Ctrl (ALUctrl),
        .ALU_op1 (ALUop1),
        .ALU_op2(ALUop2),
        .ALU_out (ALUout)
    );

    gprod2 u_gprod2 (
        .rs1    (ALUop1[15:0]),
        .rs2    (regOp2[15:0]),
        .result (gprodResult)
    );

    matvec2 u_matvec2 (
        .rs1    (ALUop1),
        .rs2    (regOp2),
        .result (matvecResult)
    );

    data_mem u_data_mem (
        .clk         (clk),
        .byte_enable (memByteEnable),
        .addr        (ALUout),
        .write_data  (memWriteData),
        .read_data   (memReadData)
    );

    load_store u_load_store (
        .mem_size    (MemSize),
        .mem_signed  (MemSigned),
        .read_data   (memReadData),
        .store_data  (regOp2),
        .mem_write   (MemWrite),
        .load_data   (loadData),
        .write_data  (memWriteData),
        .byte_enable (memByteEnable)
    );

    always_comb begin
        case (ResultSrc)
            RESULT_MEM:    writebackData = loadData;
            RESULT_PC4:    writebackData = PCPlus4;
            RESULT_IMM:    writebackData = ImmOp;
            RESULT_PC_IMM: writebackData = PCPlusImm;
            RESULT_GPROD2: writebackData = gprodResult;
            RESULT_MATVEC2: writebackData = matvecResult;
            default:       writebackData = ALUout;
        endcase
    end

endmodule

