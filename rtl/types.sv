/* verilator lint_off UNUSEDSIGNAL */  // writes_reg only reads rd and reg_write
// Guarded so top.sv can `include it: the tb/doit.sh flow only passes top.sv
// and finds modules with -y, which cannot locate packages on its own.
`ifndef TYPES_SV
`define TYPES_SV

package types;
    // Memory map
    localparam logic [31:0] INSTR_BASE       = 32'hBFC0_0000;
    localparam int          INSTR_ADDR_WIDTH = 16;       // 64 KiB: room for the ML-KEM programs
    localparam int          DATA_ADDR_WIDTH  = 17;       // 128 KiB
    localparam int          DATA_LOAD_BASE   = 'h1_0000; // data.hex / +DATA is loaded here (pdf input array)

    localparam logic [31:0] NO_OP            = 32'h0000_0013; // addi x0, x0, 0

    // $readmemh on a missing file warns or aborts depending on the simulator, so check first.
    function automatic bit file_exists(string path);
        int fd;
        fd = $fopen(path, "r");
        if (fd == 0) return 0;
        $fclose(fd);
        return 1;
    endfunction

    // ----- Instruction encoding -----

    // R-type field layout; the other formats reuse opcode, rd, funct3 and rs1 at the same bits.
    typedef struct packed {
        logic [6:0] funct7;
        logic [4:0] rs2;
        logic [4:0] rs1;
        logic [2:0] funct3;
        logic [4:0] rd;
        logic [6:0] opcode;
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
        OPCODE_CUSTOM0 = 7'b0001011, // MODMULQ
        OPCODE_CUSTOM1 = 7'b0101011, // Keccak state operations
        OPCODE_CUSTOM2 = 7'b1011011, // GPROD2, MATVEC2
        OPCODE_BRANCH = 7'b1100011,
        OPCODE_LUI    = 7'b0110111,
        OPCODE_AUIPC  = 7'b0010111,
        OPCODE_JALR   = 7'b1100111,
        OPCODE_JAL    = 7'b1101111,
        OPCODE_SYSTEM = 7'b1110011  // Only csrr rd, mcause
    } opcode_t;

    localparam logic [2:0]  FUNCT3_CSRRS = 3'b010;
    localparam logic [11:0] CSR_MCAUSE   = 12'h342;

    // funct3 for OP / OP-IMM
    typedef enum logic [2:0] {
        FUNCT3_ADD_SUB, FUNCT3_SLL, FUNCT3_SLT, FUNCT3_SLTU,
        FUNCT3_XOR, FUNCT3_SRL_SRA, FUNCT3_OR, FUNCT3_AND
    } funct3_alu_t;

    // funct7 for OP (R-type)
    localparam logic [6:0] FUNCT7_BASE   = 7'b0000000;  // add, sll, slt, sltu, xor, srl, or, and
    localparam logic [6:0] FUNCT7_ALT    = 7'b0100000;  // sub, sra
    localparam logic [6:0] FUNCT7_MULDIV = 7'b0000001;  // RV32M

    // funct3 for RV32M. Only the multiplies are implemented.
    typedef enum logic [2:0] {
        FUNCT3_MUL, FUNCT3_MULH, FUNCT3_MULHSU, FUNCT3_MULHU,
        FUNCT3_DIV, FUNCT3_DIVU, FUNCT3_REM, FUNCT3_REMU
    } funct3_muldiv_t;

    // MODMULQ is an R-type instruction in the custom-0 opcode space.
    localparam logic [2:0] FUNCT3_MODMULQ = 3'b000;
    localparam logic [6:0] FUNCT7_MODMULQ = 7'b0000000;

    // Custom-1 uses funct7 = 0. rs1 holds the word index or round number.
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

    // Geometric algebra / matrix extension: R-type in custom-2 with funct7 = 0.
    localparam logic [2:0] FUNCT3_GPROD2  = 3'b000;
    localparam logic [2:0] FUNCT3_MATVEC2 = 3'b001;

    typedef enum logic [1:0] {
        GA_NONE, GA_GPROD2, GA_MATVEC2
    } ga_op_t;

    // funct3 for BRANCH
    typedef enum logic [2:0] {
        BEQ  = 3'b000,
        BNE  = 3'b001,
        BLT  = 3'b100,
        BGE  = 3'b101,
        BLTU = 3'b110,
        BGEU = 3'b111
    } branch_t;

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
        PC_OFFSET,  // PC + imm (JAL)
        PC_REG,     // rs1 + imm (JALR)
        PC_BRANCH   // PC + imm if the branch condition holds
    } pc_src_t;

    typedef enum logic [2:0] {
        RESULT_ALU    = 3'b000,
        RESULT_MEM    = 3'b001,
        RESULT_IMM    = 3'b010,
        RESULT_PC_IMM = 3'b011,
        RESULT_PC4    = 3'b100
    } result_src_t;

    // ----- Branch prediction -----

    // Predictor-specific state saved with each prediction (e.g. the counter index used),
    // carried down the pipeline and handed back with the outcome.
    localparam int BP_META_W = 64;

    // What the predictor guessed for one instruction.
    typedef struct packed {
        logic [31:0]          pred_pc;
        logic [BP_META_W-1:0] meta;
    } bp_pred_t;

    // What actually happened, sent back to train the predictor.
    typedef struct packed {
        logic                 valid;
        logic [31:0]          pc;
        logic                 taken;
        logic [31:0]          target;
        logic [BP_META_W-1:0] meta;
    } bp_update_t;

    // Execute -> Fetch: restart fetching at pc.
    typedef struct packed {
        logic        valid;
        logic [31:0] pc;
    } redirect_t;

    // ----- Signal groups -----

    // One source operand: everything forwarding needs.
    typedef struct packed {
        logic [4:0]  addr;
        logic [31:0] value;
        logic        used;          // The instruction actually reads this register.
    } src_reg_t;

    // Controls used in Execute.
    typedef struct packed {
        alu_ctrl_t   alu_ctrl;
        logic        alu_src;       // 1: ALU operand B is the immediate.
        pc_src_t     pc_src;        // Sequential, branch, or jump.
        branch_t     branch_type;   // Branch comparison (funct3).
        // Post-quantum extension
        logic           muldiv;     // RV32M multiply: the result comes from the multiplier.
        funct3_muldiv_t muldiv_op;
        logic           modmulq;    // The result comes from the modular multiplier.
        keccak_op_t     keccak_op;  // Keccak state operation (KECCAK_IDLE for none).
        // Geometric algebra / matrix extension
        ga_op_t         ga_op;      // The result comes from gprod2 or matvec2.
        // Exception handling
        logic           illegal;        // Not a supported encoding: skipped, mcause = 2.
        logic           check_overflow; // ADD, ADDI or SUB: skipped on signed overflow, mcause = 24.
        logic           read_mcause;    // csrr rd, mcause.
    } ex_ctrl_t;

    // Controls used in Memory.
    typedef struct packed {
        logic        write;
        mem_size_t   size;          // Byte, halfword, or word.
        logic        is_signed;     // Sign-extend narrow loads.
    } mem_ctrl_t;

    // Controls used in Write Back.
    typedef struct packed {
        logic [4:0]  rd;
        logic        reg_write;
        result_src_t result_src;
    } wb_ctrl_t;

    // ----- Pipeline register contents -----

    // Every pipeline register carries `valid`: 1 for a real instruction, 0 for a bubble
    // (reset, flush or stall). Writes are gated by it, and the testbenches use it to see
    // which instructions retire. A cleared register is a bubble: all of its enums are 0.

    // IF/ID
    typedef struct packed {
        logic         valid;
        instruction_t instr;
        logic [31:0]  pc;
        bp_pred_t     bp_pred;
    } fetch_data_t;

    // ID/EX
    typedef struct packed {
        logic        valid;
        logic [31:0] pc;
        bp_pred_t    bp_pred;
        logic [31:0] imm;           // Sign-extended immediate.
        src_reg_t    rs1;
        src_reg_t    rs2;
        ex_ctrl_t    ex;
        mem_ctrl_t   mem;
        wb_ctrl_t    wb;
    } decode_data_t;

    // EX/MEM
    typedef struct packed {
        logic        valid;
        logic [31:0] pc;
        logic [31:0] result;        // Value to write back, or the address for loads/stores.
        logic [31:0] store_data;    // Forwarded rs2 value for stores.
        mem_ctrl_t   mem;
        wb_ctrl_t    wb;
    } execute_data_t;

    // MEM/WB, also the forwarding source for both M and W.
    typedef struct packed {
        logic        valid;         // An instruction is retiring (for tracing / counting).
        logic [31:0] pc;
        logic [31:0] value;
        logic [4:0]  rd;
        logic        reg_write;     // Already cleared for bubbles.
    } writeback_data_t;

    // Does this result write register addr?
    function automatic logic writes_reg(writeback_data_t wb_data, logic [4:0] addr);
        return wb_data.reg_write && wb_data.rd != 5'd0 && wb_data.rd == addr;
    endfunction

endpackage

`endif // TYPES_SV
