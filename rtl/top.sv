module top
    import types::*;
(
    input   logic clk,
    input   logic rst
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
    logic [31:0] nextPC;
    logic redirect;
    logic [31:0] redirect_pc;
    logic stall_if;
    logic stall_id;
    logic flush_id;
    logic flush_ex;
    pc_src_t decodedPCsrc;

    instruction_t instr_F;
    instruction_t instr_D;
    logic [31:0] pc_D;
    logic [31:0] ImmOp;
    logic [31:0] ALUout;

    logic [31:0]   rs1_read_D;
    logic [31:0]   rs2_read_D;
    logic [31:0]   rs1_value_D;
    logic [31:0]   rs2_value_D;
    logic [31:0]   ALUop2;

    logic [31:0]   rs1_value_E;
    logic [31:0]   rs2_value_E;
    logic [4:0]    rs1_E;
    logic [4:0]    rs2_E;
    logic          uses_rs1_E;
    logic          uses_rs2_E;
    logic [1:0]    forward_a;
    logic [1:0]    forward_b;
    logic [31:0]   rs1_forwarded_E;
    logic [31:0]   rs2_forwarded_E;
    logic [31:0]   imm_E;
    logic [3:0]    alu_ctrl_E;
    logic          alu_src_E;
    logic [31:0]   pc_E;
    logic [2:0]    funct3_E;
    pc_src_t       pc_src_E;
    logic [4:0]    rd_E;
    result_src_t   result_src_E;
    logic          reg_write_E;
    logic          mem_write_E;
    mem_size_t     mem_size_E;
    logic          mem_signed_E;
    
    logic             RegWrite;
    logic [3:0]       ALUctrl;
    logic             ALUsrc;
    imm_type_t        ImmSrc;
    result_src_t      ResultSrc;
    logic             MemWrite;
    mem_size_t        MemSize;
    logic             MemSigned;
    logic             uses_rs1_D;
    logic             uses_rs2_D;

    logic [31:0] memReadData;
    logic [31:0] memWriteData;
    logic [3:0]  memByteEnable;
    logic [31:0] loadData;
    logic [31:0] alu_result_M;
    logic [31:0] store_data_M;
    logic [31:0] pc_M;
    logic [31:0] imm_M;
    logic [4:0]  rd_M;
    logic        mem_write_M;
    mem_size_t   mem_size_M;
    logic        mem_signed_M;
    logic        reg_write_M;
    result_src_t result_src_M;
    logic [31:0] writeback_value_M;

    logic [31:0] writeback_value_W;
    logic [4:0]  rd_W;
    logic        reg_write_W;

    assign PCPlus4 = PC + 32'd4;

    assign nextPC = redirect ? redirect_pc : (stall_if ? PC : PCPlus4);

    pcreg u_pcreg (
        // Inputs
        .clk      (clk),
        .rst      (rst),
        .next_pc  (nextPC),
        // Output
        .pc       (PC)
    );

    instr_mem u_instr_mem(
        // Input
        .addr (PC),
        // Output
        .instr (instr_F)
    );

    fd_reg u_fd_reg (
        // Inputs from Fetch
        .clk     (clk),
        .rst     (rst),
        .stall_id(stall_id),
        .flush_id(flush_id),
        .instr_F (instr_F),
        .pc_F    (PC),
        // Outputs to Decode
        .instr_D (instr_D),
        .pc_D    (pc_D)
    );

    control_unit u_control_unit(
        // Inputs: instruction fields
        .opcode (instr_D.opcode),
        .funct3 (instr_D.funct3),
        .funct7b5(instr_D.funct7[5]),
        // Outputs: decoded control signals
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

    sign_extend u_sign_ext (
        .curr_instr(instr_D),
        .imm_src(ImmSrc),
        .sign_extended_imm(ImmOp)
    );

    regfile u_regfile (
        .clk(clk),
        .read_addr1(instr_D.rs1),
        .read_addr2(instr_D.rs2),
        .write_addr(rd_W),
        .write_en(reg_write_W && !rst),
        .write_data(writeback_value_W),
        .read_data1(rs1_read_D),
        .read_data2(rs2_read_D)
    );

    // Decode can capture an operand on the same edge that Write Back updates it.
    assign rs1_value_D = (reg_write_W && rd_W != 5'd0 && rd_W == instr_D.rs1)
                         ? writeback_value_W : rs1_read_D;
    assign rs2_value_D = (reg_write_W && rd_W != 5'd0 && rd_W == instr_D.rs2)
                         ? writeback_value_W : rs2_read_D;

    assign uses_rs1_D = instr_D.opcode inside {
        OPCODE_OP, OPCODE_OP_IMM, OPCODE_LOAD, OPCODE_STORE, OPCODE_BRANCH, OPCODE_JALR
    };
    assign uses_rs2_D = instr_D.opcode inside {OPCODE_OP, OPCODE_STORE, OPCODE_BRANCH};

    de_reg u_de_reg (
        .clk      (clk),
        .rst      (rst),
        .flush_ex (flush_ex),

        // Inputs from Decode
        .pc_D         (pc_D),
        .imm_D        (ImmOp),
        .rs1_value_D  (rs1_value_D),
        .rs2_value_D  (rs2_value_D),
        .rs1_D        (instr_D.rs1),
        .rs2_D        (instr_D.rs2),
        .rd_D         (instr_D.rd),
        .uses_rs1_D   (uses_rs1_D),
        .uses_rs2_D   (uses_rs2_D),
        .funct3_D     (instr_D.funct3),
        .reg_write_D  (RegWrite),
        .alu_ctrl_D   (ALUctrl),
        .alu_src_D    (ALUsrc),
        .pc_src_D     (decodedPCsrc),
        .result_src_D (ResultSrc),
        .mem_write_D  (MemWrite),
        .mem_size_D   (MemSize),
        .mem_signed_D (MemSigned),

        // Outputs to Execute
        .pc_E         (pc_E),
        .imm_E        (imm_E),
        .rs1_value_E  (rs1_value_E),
        .rs2_value_E  (rs2_value_E),
        .rs1_E        (rs1_E),
        .rs2_E        (rs2_E),
        .rd_E         (rd_E),
        .uses_rs1_E   (uses_rs1_E),
        .uses_rs2_E   (uses_rs2_E),
        .funct3_E     (funct3_E),
        .reg_write_E  (reg_write_E),
        .alu_ctrl_E   (alu_ctrl_E),
        .alu_src_E    (alu_src_E),
        .pc_src_E     (pc_src_E),
        .result_src_E (result_src_E),
        .mem_write_E  (mem_write_E),
        .mem_size_E   (mem_size_E),
        .mem_signed_E (mem_signed_E)
    );

    branch_unit u_branch_unit (
        // Inputs from Execute
        .pc          (pc_E),
        .rs1         (rs1_forwarded_E),
        .rs2         (rs2_forwarded_E),
        .imm         (imm_E),
        .branch_type (branch_t'(funct3_E)),
        .pc_src      (pc_src_E),
        // Outputs back to Fetch
        .redirect    (redirect),
        .redirect_pc (redirect_pc)
    );

    hazard_unit u_hazard_unit (
        // Use x0 for unused source fields so they cannot cause a load stall.
        .rs1_if_id         (uses_rs1_D ? instr_D.rs1 : 5'd0),
        .rs2_if_id         (uses_rs2_D ? instr_D.rs2 : 5'd0),
        .rsd_id_ex         (rd_E),
        .result_src        (result_src_E),
        .branch_mispredict (redirect),
        // Hold Fetch or Decode, or insert a bubble into Decode or Execute.
        .stall_if          (stall_if),
        .stall_id          (stall_id),
        .flush_id          (flush_id),
        .flush_ex          (flush_ex)
    );

    forwarding_unit u_forwarding_unit (
        .rs1_ex            (rs1_E),
        .rs2_ex            (rs2_E),
        .uses_rs1_ex       (uses_rs1_E),
        .uses_rs2_ex       (uses_rs2_E),
        .rd_mem            (rd_M),
        .reg_write_mem     (reg_write_M),
        // A dependent instruction stalls one cycle and gets a load from Write Back.
        .mem_result_ready  (result_src_M != RESULT_MEM),
        .rd_wb             (rd_W),
        .reg_write_wb      (reg_write_W),
        .forward_a         (forward_a),
        .forward_b         (forward_b)
    );

    always_comb begin
        case (forward_a)
            2'b10:   rs1_forwarded_E = writeback_value_M;
            2'b01:   rs1_forwarded_E = writeback_value_W;
            default: rs1_forwarded_E = rs1_value_E;
        endcase

        case (forward_b)
            2'b10:   rs2_forwarded_E = writeback_value_M;
            2'b01:   rs2_forwarded_E = writeback_value_W;
            default: rs2_forwarded_E = rs2_value_E;
        endcase
    end

    assign ALUop2 = alu_src_E ? imm_E : rs2_forwarded_E;

    alu u_alu(
        .ALU_Ctrl (alu_ctrl_E),
        .ALU_op1 (rs1_forwarded_E),
        .ALU_op2(ALUop2),
        .ALU_out (ALUout)
    );

    em_reg u_em_reg (
        .clk          (clk),
        .rst          (rst),
        // Inputs from Execute
        .alu_result_E (ALUout),
        .store_data_E (rs2_forwarded_E),
        .pc_E         (pc_E),
        .imm_E        (imm_E),
        .rd_E         (rd_E),
        .mem_write_E  (mem_write_E),
        .mem_size_E   (mem_size_E),
        .mem_signed_E (mem_signed_E),
        .reg_write_E  (reg_write_E),
        .result_src_E (result_src_E),
        // Outputs to Memory
        .alu_result_M (alu_result_M),
        .store_data_M (store_data_M),
        .pc_M         (pc_M),
        .imm_M        (imm_M),
        .rd_M         (rd_M),
        .mem_write_M  (mem_write_M),
        .mem_size_M   (mem_size_M),
        .mem_signed_M (mem_signed_M),
        .reg_write_M  (reg_write_M),
        .result_src_M (result_src_M)
    );

    data_mem u_data_mem (
        .clk         (clk),
        .byte_enable (memByteEnable),
        .addr        (alu_result_M),
        .write_data  (memWriteData),
        .read_data   (memReadData)
    );

    load_store u_load_store (
        .mem_size    (mem_size_M),
        .mem_signed  (mem_signed_M),
        .read_data   (memReadData),
        .store_data  (store_data_M),
        .mem_write   (mem_write_M && !rst),
        .load_data   (loadData),
        .write_data  (memWriteData),
        .byte_enable (memByteEnable)
    );

    always_comb begin
        case (result_src_M)
            RESULT_MEM:    writeback_value_M = loadData;
            RESULT_PC4:    writeback_value_M = pc_M + 32'd4;
            RESULT_IMM:    writeback_value_M = imm_M;
            RESULT_PC_IMM: writeback_value_M = pc_M + imm_M;
            default:       writeback_value_M = alu_result_M;
        endcase
    end

    mw_reg u_mw_reg (
        .clk               (clk),
        .rst               (rst),
        // Inputs from Memory
        .writeback_value_M (writeback_value_M),
        .rd_M              (rd_M),
        .reg_write_M       (reg_write_M),
        // Outputs to the register file
        .writeback_value_W (writeback_value_W),
        .rd_W              (rd_W),
        .reg_write_W       (reg_write_W)
    );

endmodule

