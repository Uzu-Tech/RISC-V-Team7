module load_store
    import types::*;
(
    input  mem_size_t  mem_size,      // Load/store size and signedness
    input  logic       mem_signed,
    input  logic [31:0] read_data,   // Load: memory data
    input  logic [31:0] store_data,  // Store: RD2
    input  logic        mem_write,   // Store enable
    output logic [31:0] load_data,   // Load: to result mux
    output logic [31:0] write_data,  // Store: to memory
    output logic [3:0]  byte_enable  // Store: byte enables
);
    // read_data starts at the requested byte address, not an aligned word.
    logic signed_bit;
    always_comb begin
        case (mem_size)
            BYTE: begin
                signed_bit = mem_signed & read_data[7];
                load_data = {{24{signed_bit}}, read_data[7:0]};
            end

            HALF_WORD: begin
                signed_bit = mem_signed & read_data[15];
                load_data = {{16{signed_bit}}, read_data[15:0]};
            end

            WORD: load_data = read_data;
            default: load_data = 32'b0;
        endcase
    end

    always_comb begin
        // Enable bit i corresponds to mem[addr + i].
        write_data = store_data;
        byte_enable = 4'b0000;
        if (mem_write) begin
            case (mem_size)
                BYTE: byte_enable = 4'b0001;
                HALF_WORD: byte_enable = 4'b0011;
                WORD: byte_enable = 4'b1111;
                default:    byte_enable = 4'b0000;
            endcase
        end
    end

endmodule
