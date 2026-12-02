module load_store (
    input  logic [2:0]  funct3,      // Load/store size and signedness
    input  logic [31:0] read_data,   // Load: memory data
    input  logic [31:0] store_data,  // Store: RD2
    input  logic        mem_write,   // Store enable
    output logic [31:0] load_data,   // Load: to result mux
    output logic [31:0] write_data,  // Store: to memory
    output logic [3:0]  byte_enable  // Store: byte enables
);

    import types::*;

    // read_data starts at the requested byte address, not an aligned word.
    always_comb begin
        case (funct3)
            LOAD_BYTE: load_data = {{24{read_data[7]}}, read_data[7:0]};
            LOAD_HALF: load_data = {{16{read_data[15]}}, read_data[15:0]};
            LOAD_WORD: load_data = read_data;
            LOAD_BYTE_UNSIGNED: load_data = {24'b0, read_data[7:0]};
            LOAD_HALF_UNSIGNED: load_data = {16'b0, read_data[15:0]};
            default: load_data = 32'b0;
        endcase
    end

    always_comb begin
        // Enable bit i corresponds to mem[addr + i].
        write_data = store_data;
        byte_enable = 4'b0000;
        if (mem_write) begin
            case (funct3)
                STORE_BYTE: byte_enable = 4'b0001;
                STORE_HALF: byte_enable = 4'b0011;
                STORE_WORD: byte_enable = 4'b1111;
                default: byte_enable = 4'b0000;
            endcase
        end
    end

endmodule
