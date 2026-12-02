module control_unit (
    input   logic [6:0]  opcode,
    input   logic [2:0] funct3,
    input   logic eq,
    input   logic funct7b5, //only bit 5 of funct7 needed
    input logic lt,   // Signed: rs1 < rs2
    input logic ltu,  // Unsigned: rs1 < rs2
    output logic reg_write,
    output logic [2:0] imm_src,
    output logic alu_src,
    output logic [3:0] alu_ctrl,
    output logic mem_write,
    output logic [1:0] pc_src,
    output logic [2:0] result_src,
    output types::mem_size_t mem_size,
    output logic mem_signed

);

    import types::*;

    always_comb begin : control_unit_logic

     //default values
        reg_write = 1'b0;
        alu_src = 1'b0;
        alu_ctrl = ALU_ADD;
        imm_src = IMM_I;
        pc_src = PC_PLUS4;
        mem_write = 1'b0;
        result_src = RESULT_ALU;
        mem_size = WORD;
        mem_signed = 1'b0;

        case (opcode)
            OPCODE_OP_IMM: begin // I-type - OP-IMM family: register–immediate ALU instructions
                if (funct3 == FUNCT3_ADD_SUB) begin
                    //ADDI: we override the two required outputs, enable reg write and use immediate value as second ALU operand
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                end
                else if (funct3 == FUNCT3_AND) begin // ANDI - enable reg write, use imm value, set alu to and
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_AND;
                end
                else if (funct3 == FUNCT3_OR) begin // ORI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_OR; // OR
                end
                else if (funct3 == FUNCT3_XOR) begin // XORI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_XOR; // XOR
                end
                else if (funct3 == FUNCT3_SLT) begin // SLTI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLT; // SLT
                end
                else if (funct3 == FUNCT3_SLTU) begin // SLTIU
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLTU; // SLTIU
                end
                else if (funct3 == FUNCT3_SLL) begin // SLLI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLL; // SLL
                end
                else if (funct3 == FUNCT3_SRL_SRA) begin // SRLI or SRAI based on funct7b5
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end
            end

            OPCODE_BRANCH: begin // B-type - Branch instructions - branch if not equal (BNE)
                    if (funct3 == BNE) begin
                        //BNE: override the two required outputs, select B-type immediate for calculating branch target address (PC + offset), and branch if registers are not equal.
                        imm_src = IMM_B;
                        pc_src = ~eq ? PC_OFFSET : PC_PLUS4;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                    else if (funct3 == BEQ) begin // BEQ
                        imm_src = IMM_B;
                        pc_src = eq ? PC_OFFSET : PC_PLUS4;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                    else if (funct3 == BLT) begin // Branch if Less Than
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLT;
                        pc_src = lt ? PC_OFFSET : PC_PLUS4;
                        end
                    else if (funct3 == BGE) begin // Branch if Greater Than or Equal
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLT;
                        pc_src = ~lt ? PC_OFFSET : PC_PLUS4;
                    end
                    else if (funct3 == BLTU) begin // Branch if Less Than Unsigned
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLTU;
                        pc_src = ltu ? PC_OFFSET : PC_PLUS4;
                    end
                    else if (funct3 == BGEU) begin // Branch if Greater Than or Equal Unsigned
                        imm_src = IMM_B;
                        alu_ctrl = ALU_SLTU;
                        pc_src = ~ltu ? PC_OFFSET : PC_PLUS4;
                    end
                end

            OPCODE_LOAD: begin // Load instructions
                case (funct3)
                    LOAD_BYTE, LOAD_HALF, LOAD_WORD,
                    LOAD_BYTE_UNSIGNED, LOAD_HALF_UNSIGNED: begin
                        reg_write = 1'b1;
                        alu_src = 1'b1;
                        result_src = RESULT_MEM;
                        mem_signed = (funct3 == LOAD_BYTE || funct3 == LOAD_HALF);
                        if (funct3 == LOAD_BYTE || funct3 == LOAD_BYTE_UNSIGNED)
                            mem_size = BYTE;
                        else if (funct3 == LOAD_HALF || funct3 == LOAD_HALF_UNSIGNED)
                            mem_size = HALF_WORD;
                        else
                            mem_size = WORD;
                    end
                    default: begin end
                endcase
            end


            OPCODE_STORE: begin // Store instructions
                case (funct3)
                    STORE_BYTE, STORE_HALF, STORE_WORD: begin
                        alu_src = 1'b1;
                        imm_src = IMM_S; // Select S-type offset
                        mem_write = 1'b1;
                        if (funct3 == STORE_BYTE)
                            mem_size = BYTE;
                        else if (funct3 == STORE_HALF)
                            mem_size = HALF_WORD;
                        else
                            mem_size = WORD;
                    end
                    default: begin end
                endcase
            end

            OPCODE_OP: begin// R-type instruction
                if (funct3 == FUNCT3_ADD_SUB) begin // ADD or SUB based on funct7b5
                    reg_write = 1'b1; // enable register write
                    alu_ctrl = funct7b5 ? ALU_SUB : ALU_ADD; // SUB if funct7b5 is 1, else ADD

                end

                else if (funct3 == FUNCT3_OR) begin // OR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_OR;
                end

                else if (funct3 == FUNCT3_AND) begin // AND
                    reg_write = 1'b1;
                    alu_ctrl = ALU_AND;
                end

                else if (funct3 == FUNCT3_SLT) begin // SLT
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLT;
                end

                else if (funct3 == FUNCT3_SLTU) begin // SLTU
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLTU;
                end

                else if (funct3 == FUNCT3_XOR) begin // XOR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_XOR;
                end

                else if (funct3 == FUNCT3_SLL) begin // SLL
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLL;
                end

                else if (funct3 == FUNCT3_SRL_SRA) begin // SRL or SRA based on funct7b5
                    reg_write = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end

            end

            OPCODE_LUI: begin // U-type: Load Upper Immediate
                reg_write = 1'b1;
                imm_src = IMM_U;
                result_src = RESULT_IMM;
            end

            OPCODE_AUIPC: begin // U-type: Add Upper Immediate to PC
                reg_write = 1'b1;
                imm_src = IMM_U;
                result_src = RESULT_PC_IMM;
            end

            OPCODE_JAL: begin // J-type: Jump and Link
                reg_write = 1'b1;
                imm_src = IMM_J;
                result_src = RESULT_PC4;
                pc_src = PC_OFFSET;
            end

            OPCODE_JALR: begin // I-type: Jump and Link Register
            if (funct3 == 3'b000) begin
                reg_write = 1'b1;
                imm_src = IMM_I;
                alu_src = 1'b1;
                alu_ctrl = ALU_ADD;
                result_src = RESULT_PC4;
                pc_src = PC_REG;
            end
        end



            default: begin end
        endcase
    end

endmodule
