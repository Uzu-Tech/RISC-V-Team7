package types;
    // Memory map
    localparam logic [31:0] INSTR_BASE       = 32'hBFC0_0000;
    localparam int          INSTR_ADDR_WIDTH = 12;   // 4 KiB
    localparam int          DATA_ADDR_WIDTH  = 17;   // 128 KiB

    localparam logic [31:0] NO_OP            = 32'h0000_0013; // addi x0, x0, 0

    typedef enum logic [3:0] {
        ALU_ADD  = 4'b0_000,
        ALU_SLL  = 4'b0_001,
        ALU_SLT  = 4'b0_010,
        ALU_SLTU = 4'b0_011,
        ALU_XOR  = 4'b0_100,
        ALU_SRL  = 4'b0_101,
        ALU_OR   = 4'b0_110,
        ALU_AND  = 4'b0_111,
        ALU_SUB  = 4'b1_000,
        ALU_SRA  = 4'b1_101
    } alu_ctrl_t;

    typedef enum logic [6:0] {
        OPCODE_LOAD   = 7'b0000011,
        OPCODE_CUSTOM_0 = 7'b0001011,
        OPCODE_OP_IMM = 7'b0010011,
        OPCODE_STORE  = 7'b0100011,
        OPCODE_OP     = 7'b0110011,
        OPCODE_BRANCH = 7'b1100011,
        OPCODE_LUI   = 7'b0110111,
        OPCODE_AUIPC = 7'b0010111,
        OPCODE_JALR = 7'b1100111,
        OPCODE_JAL  = 7'b1101111
    } opcode_t;

    // funct3 for OP / OP-IMM
    typedef enum logic [2:0] {
        FUNCT3_ADD_SUB, FUNCT3_SLL, FUNCT3_SLT, FUNCT3_SLTU,
        FUNCT3_XOR, FUNCT3_SRL_SRA, FUNCT3_OR, FUNCT3_AND
    } funct3_alu_t;

    // funct3 for BRANCH
    typedef enum logic [2:0] {
        BEQ  = 3'b000,
        BNE  = 3'b001,
        BLT  = 3'b100,
        BGE  = 3'b101,
        BLTU = 3'b110,
        BGEU = 3'b111
    } branch_t;
//changed because default enum values didnt match correct risc-v encoding for last 4

    // Memory access width
    typedef enum logic [1:0] {
        BYTE, HALF_WORD, WORD
    } mem_size_t;

    // Immediate format selector for sign_extend
    typedef enum logic [2:0] {
        IMM_I, IMM_B, IMM_S, IMM_U, IMM_J
    } imm_type_t;

    typedef enum logic [1:0] {
        PC_PLUS4,   // Next instruction
        PC_OFFSET,  // PC + imm
        PC_REG,     // rs1 + imm
        PC_BRANCH
    } pc_src_t;


    typedef enum logic [2:0] {
        RESULT_ALU    = 3'b000,
        RESULT_MEM    = 3'b001,
        RESULT_IMM    = 3'b010,
        RESULT_PC_IMM = 3'b011,
        RESULT_PC4    = 3'b100,
        RESULT_GPROD2 = 3'b101,
        RESULT_MATVEC2 = 3'b110
    } result_src_t;


endpackage
