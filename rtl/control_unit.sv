module control_unit (
    input   logic [6:0]  opcode,
    input   logic [2:0] funct3,
    input   logic eq,
    output logic reg_write,
    output logic alu_src,
    output logic [3:0] alu_ctrl,
    output logic [1:0] imm_src,
    output logic pc_src,
    output logic mem_write,
    output logic result_src
);

    always_comb begin : control_unit_logic
        // Default values
        mem_write = 1'b0;//write to data memory set to 0
        result_src = 1'b0; //register write defaults to ALU result
        reg_write = 1'b0; //disable register write by default
        alu_src = 1'b0; // use register value as second ALU operand by default
        alu_ctrl = 4'b0000; // default ALU operation (ADD)
        imm_src = 2'b00; // I-type immediate by default
        pc_src = 1'b0; // select squaential next PC

        case (opcode)
            7'b0010011: begin // I-type - OP-IMM family: register–immediate ALU instructions
                if (funct3 == 3'b000) begin 
                    //ADDI: we override the two required outputs
                    reg_write = 1'b1; // enable register write
                    alu_src = 1'b1; // use immediate value as second ALU operand
                end
            end

            7'b1100011: begin // B-type - Branch instructions - branch if not equal (BNE)
                if (funct3 == 3'b001) begin //BNE
                    //BNE: override the two required outputs
                    imm_src = 2'b01; // use B-type immediate value as second ALU operand
                    pc_src = ~eq; // select branch target address if not equal
                    alu_ctrl = 4'b0001; // set ALU control to perform subtraction for comparison - CHECK IF SUB is 0 or 1 or 2 or 3!!!!
                end
            end

            7'b0000011: begin // Load instructions
                case (funct3)
                    3'b000, 3'b001, 3'b010, 3'b100, 3'b101: begin // LB, LH, LW, LBU, LHU
                        reg_write = 1'b1;
                        alu_src = 1'b1;
                        result_src = 1'b1;
                    end
                    default: begin end
                endcase
            end


            7'b0100011: begin // Store instructions
                case (funct3)
                    3'b000, 3'b001, 3'b010: begin // SB, SH, SW
                        alu_src = 1'b1;
                        imm_src = 2'b10; // Select S-type offset
                        mem_write = 1'b1;
                    end
                    default: begin end
                endcase
            end

            default: begin
                reg_write = 1'b0;
                alu_src = 1'b0;
                alu_ctrl = 4'b0000;
                imm_src = 2'b00;
                pc_src = 1'b0;
            end
        endcase
    end

endmodule
