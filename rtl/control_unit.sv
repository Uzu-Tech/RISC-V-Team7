module control_unit (
    input   logic [6:0]  opcode,
    input   logic [2:0] funct3,
    input   logic eq,
    input   logic funct7b5, //only bit 5 of funct7 needed
    output logic reg_write,
    output logic [1:0] imm_src,
    output logic alu_src,
    output logic [3:0] alu_ctrl,
    output logic mem_write,
    output logic result_src,
    output logic pc_src
);

    import types::*;

    always_comb begin : control_unit_logic

     //default values
        reg_write = 1'b0;
        alu_src = 1'b0;
        alu_ctrl = ALU_ADD;
        imm_src = 2'b00;
        pc_src = 1'b0;
        mem_write = 1'b0;
        result_src = 1'b0;

        case (opcode)
            7'b0010011: begin // I-type - OP-IMM family: register–immediate ALU instructions
                if (funct3 == 3'b000) begin
                    //ADDI: we override the two required outputs, enable reg write and use immediate value as second ALU operand
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                end
                else if (funct3 == 3'b111) begin // ANDI - enable reg write, use imm value, set alu to and
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_AND;
                end
                else if (funct3 == 3'b110) begin // ORI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_OR; // OR
                end
                else if (funct3 == 3'b100) begin // XORI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_XOR; // XOR
                end
                else if (funct3 == 3'b010) begin // SLTI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLT; // SLT
                end
                else if (funct3 == 3'b011) begin // SLTIU
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLTU; // SLTIU
                end
                else if (funct3 == 3'b001) begin // SLLI
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = ALU_SLL; // SLL
                end
                else if (funct3 == 3'b101) begin // SRLI or SRAI based on funct7b5
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end
            end

            7'b1100011: begin // B-type - Branch instructions - branch if not equal (BNE)
                if (funct3 == 3'b001) begin
                    //BNE: override the two required outputs, select B-type immediate for calculating branch target address (PC + offset), and branch if registers are not equal.
                    imm_src = 2'b01;
                    pc_src = ~eq;
                    alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                end
                    else if (funct3 == 3'b000) begin // BEQ
                        imm_src = 2'b01;
                        pc_src = eq;
                        alu_ctrl = ALU_SUB; // set ALU control to perform subtraction for comparison
                    end
                end

            OPCODE_LOAD: begin // Load instructions
                case (funct3)
                    LOAD_BYTE, LOAD_HALF, LOAD_WORD,
                    LOAD_BYTE_UNSIGNED, LOAD_HALF_UNSIGNED: begin
                        reg_write = 1'b1;
                        alu_src = 1'b1;
                        result_src = 1'b1;
                    end
                    default: begin end
                endcase
            end


            OPCODE_STORE: begin // Store instructions
                case (funct3)
                    STORE_BYTE, STORE_HALF, STORE_WORD: begin
                        alu_src = 1'b1;
                        imm_src = 2'b10; // Select S-type offset
                        mem_write = 1'b1;
                    end
                    default: begin end
                endcase
            end

            7'b0110011: begin// R-type instruction
                if (funct3 == 3'b000) begin // ADD or SUB based on funct7b5
                    reg_write = 1'b1; // enable register write
                    alu_ctrl = funct7b5 ? ALU_SUB : ALU_ADD; // SUB if funct7b5 is 1, else ADD

                end

                else if (funct3 == 3'b110) begin // OR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_OR;
                end

                else if (funct3 == 3'b111) begin // AND
                    reg_write = 1'b1;
                    alu_ctrl = ALU_AND;
                end

                else if (funct3 == 3'b010) begin // SLT
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLT;
                end

                else if (funct3 == 3'b011) begin // SLTU
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLTU;
                end

                else if (funct3 == 3'b100) begin // XOR
                    reg_write = 1'b1;
                    alu_ctrl = ALU_XOR;
                end

                else if (funct3 == 3'b001) begin // SLL
                    reg_write = 1'b1;
                    alu_ctrl = ALU_SLL;
                end

                else if (funct3 == 3'b101) begin // SRL or SRA based on funct7b5
                    reg_write = 1'b1;
                    alu_ctrl = funct7b5 ? ALU_SRA : ALU_SRL; // SRA if funct7b5 is 1, else SRL
                end

            end



            default: begin end
        endcase
    end

endmodule
