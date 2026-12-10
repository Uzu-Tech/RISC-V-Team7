// Guarded so top.sv can `include it: the tb/doit.sh flow only passes top.sv
// and finds modules with -y, which cannot locate packages on its own.
`ifndef TYPES_SV
`define TYPES_SV

package types;
    // Memory map
    localparam logic [31:0] INSTR_BASE       = 32'hBFC0_0000;
    localparam int          INSTR_ADDR_WIDTH = 16;   // 64 KiB
    localparam int          DATA_ADDR_WIDTH  = 17;   // 128 KiB
    localparam int          DATA_LOAD_BASE   = 'h1_0000; // data.hex / +DATA is loaded here (pdf input array)

    // $readmemh on a missing file warns or aborts depending on the simulator, so check first.
    function automatic bit file_exists(string path);
        int fd;
        fd = $fopen(path, "r");
        if (fd == 0) return 0;
        $fclose(fd);
        return 1;
    endfunction

    localparam logic [31:0] NO_OP            = 32'h0000_0013; // addi x0, x0, 0

    // R-type field layout; the other formats reuse opcode, rd, funct3 and rs1 at the same bits.
    typedef struct packed {
        logic [6:0]  funct7;
        logic [4:0]  rs2;
        logic [4:0]  rs1;
        logic [2:0]  funct3;
        logic [4:0]  rd;
        logic [6:0]  opcode;
    } instruction_t;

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
        OPCODE_OP_IMM = 7'b0010011,
        OPCODE_STORE  = 7'b0100011,
        OPCODE_OP     = 7'b0110011,
        OPCODE_CUSTOM0 = 7'b0001011,
        OPCODE_CUSTOM1 = 7'b0101011,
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

    // funct7 for OP (R-type)
    localparam logic [6:0] FUNCT7_BASE   = 7'b0000000;  // add, sll, slt, sltu, xor, srl, or, and
    localparam logic [6:0] FUNCT7_ALT    = 7'b0100000;  // sub, sra
    localparam logic [6:0] FUNCT7_MULDIV = 7'b0000001;

    typedef enum logic [2:0] {
        FUNCT3_MUL, FUNCT3_MULH, FUNCT3_MULHSU, FUNCT3_MULHU,
        FUNCT3_DIV, FUNCT3_DIVU, FUNCT3_REM, FUNCT3_REMU
    } funct3_muldiv_t;

    // MODMULQ is an R-type instruction in the custom-0 opcode space.
    localparam logic [2:0] FUNCT3_MODMULQ = 3'b000;
    localparam logic [6:0] FUNCT7_MODMULQ = 7'b0000000;

    // Custom-1 uses funct7=0. rs1 holds the word index or round number.
    localparam logic [2:0] FUNCT3_KWR    = 3'b000;
    localparam logic [2:0] FUNCT3_KRD    = 3'b001;
    localparam logic [2:0] FUNCT3_KROUND = 3'b010;

    localparam logic [2:0] FUNCT3_KXOR   = 3'b011;
    localparam logic [2:0] FUNCT3_KCLEAR = 3'b100;
    localparam logic [2:0] FUNCT3_KPERM  = 3'b101;

    typedef enum logic [2:0] {
        KECCAK_IDLE, KECCAK_WRITE, KECCAK_READ, KECCAK_ROUND,
        KECCAK_XOR, KECCAK_CLEAR, KECCAK_PERMUTE
    } keccak_op_t;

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
        RESULT_PC4    = 3'b100
    } result_src_t;

    // Every pipeline register carries `valid`: 1 for a real instruction, 0 for a bubble
    // (reset, flush or stall). Writes are gated by it, and the testbenches use it to see
    // which instructions retire.

    // Decode output saved by ID/EX.
    typedef struct packed {
        logic        valid;       // A real instruction, not a bubble.
        logic [31:0] pc;          // Instruction address for PC-relative operations.
        logic [31:0] imm;         // Immediate after sign extension.
        logic [31:0] rs1_value;   // Value read from the first source register.
        logic [31:0] rs2_value;   // Value read from the second source register.
        logic [4:0]  rs1;         // First source register number for forwarding.
        logic [4:0]  rs2;         // Second source register number for forwarding.
        logic [4:0]  rd;          // Destination register number.
        logic        uses_rs1;    // Whether the instruction reads rs1.
        logic        uses_rs2;    // Whether the instruction reads rs2.
        logic [2:0]  funct3;      // Branch comparison or RV32M operation code.
        logic        reg_write;   // Enables the register-file write in Write Back.
        logic [3:0]  alu_ctrl;    // Selects the ALU operation.
        logic        muldiv;     // Selects a standard RV32M operation.
        logic        modmulq;     // Selects the modular multiplier result.
        keccak_op_t  keccak_op;   // Selects a Keccak state operation.
        logic        alu_src;     // Selects the immediate for ALU operand B when high.
        pc_src_t     pc_src;      // Selects sequential, branch, or jump behavior.
        result_src_t result_src;  // Selects the result to write back.
        logic        mem_write;   // Enables the data-memory write in Memory.
        mem_size_t   mem_size;    // Selects byte, halfword, or word access.
        logic        mem_signed;  // Sign-extends narrow loads when high.
    } decode_data_t;

    // Execute output saved by EX/MEM.
    typedef struct packed {
        logic        valid;
        logic [31:0] alu_result;  // Arithmetic result or data-memory address.
        logic [31:0] store_data;  // Forwarded rs2 value for stores.
        logic [31:0] pc;
        logic [31:0] imm;
        logic [4:0]  rd;
        logic        mem_write;
        mem_size_t   mem_size;
        logic        mem_signed;
        logic        reg_write;
        result_src_t result_src;
    } execute_data_t;

    // Memory's selected result and its register-file write controls.
    typedef struct packed {
        logic [31:0] value;
        logic [4:0]  rd;
        logic        reg_write;
    } writeback_data_t;

endpackage

`endif // TYPES_SV
