module load_store (
    input  logic [2:0]  funct3,      // Both: selects size and load signedness
    input  logic [31:0] read_data,   // Load: data coming from memory
    input  logic [31:0] store_data,  // Store: data coming from register RD2
    input  logic        mem_write,   // Store: enables a memory write
    output logic [31:0] load_data,   // Load: formatted data to the result mux
    output logic [31:0] write_data,  // Store: data going to memory
    output logic [3:0]  byte_enable  // Store: selects which memory bytes to write
);

    // Memory returns bytes starting at the exact ALU address, so the
    // requested byte/halfword is already in the lowest bits of read_data.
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
        // Pass the register value through; memory writes only enabled bytes.
        // Enable bit i corresponds to mem[addr + i].
        write_data = store_data;
        byte_enable = 4'b0000;
        if (mem_write) begin
            case (funct3)
                3'b000: byte_enable = 4'b0001; // SB: one byte
                3'b001: byte_enable = 4'b0011; // SH: two bytes
                3'b010: byte_enable = 4'b1111; // SW: four bytes
                default: byte_enable = 4'b0000;
            endcase
        end
    end

endmodule
