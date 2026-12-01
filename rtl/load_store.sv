module load_store (
    input  logic [2:0]  funct3,      // Load/store size and signedness
    input  logic [31:0] read_data,   // Load: memory data
    input  logic [31:0] store_data,  // Store: RD2
    input  logic        mem_write,   // Store enable
    output logic [31:0] load_data,   // Load: to result mux
    output logic [31:0] write_data,  // Store: to memory
    output logic [3:0]  byte_enable  // Store: byte enables
);

    // read_data starts at the requested byte address, not an aligned word.
    always_comb begin
        case (funct3)
            3'b000: load_data = {{24{read_data[7]}}, read_data[7:0]};   // LB
            3'b001: load_data = {{16{read_data[15]}}, read_data[15:0]}; // LH
            3'b010: load_data = read_data;                           // LW
            3'b100: load_data = {24'b0, read_data[7:0]};              // LBU
            3'b101: load_data = {16'b0, read_data[15:0]};             // LHU
            default: load_data = 32'b0;
        endcase
    end

    always_comb begin
        // Enable bit i corresponds to mem[addr + i].
        write_data = store_data;
        byte_enable = 4'b0000;
        if (mem_write) begin
            case (funct3)
                3'b000: byte_enable = 4'b0001; // SB
                3'b001: byte_enable = 4'b0011; // SH
                3'b010: byte_enable = 4'b1111; // SW
                default: byte_enable = 4'b0000;
            endcase
        end
    end

endmodule
