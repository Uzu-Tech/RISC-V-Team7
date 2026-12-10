/* verilator lint_off UNUSEDSIGNAL */  // ctrl.write arrives as write_en
module load_store
    import types::*;
(
    input  mem_ctrl_t   ctrl,
    input  logic        write_en,     // ctrl.write, already gated by valid and reset
    input  logic [31:0] read_data,    // Starts at the requested byte address

    output logic [31:0] load_data,    // Load: to the result mux
    output logic [3:0]  byte_enable   // Store: bit i writes mem[addr + i]
);
    always_comb begin
        // Loading
        case (ctrl.size)
            BYTE:      load_data = {{24{ctrl.is_signed && read_data[7]}},  read_data[7:0]};
            HALF_WORD: load_data = {{16{ctrl.is_signed && read_data[15]}}, read_data[15:0]};
            default:   load_data = read_data;
        endcase

        // Storing
        case (ctrl.size)
            BYTE:      byte_enable = 4'b0001;
            HALF_WORD: byte_enable = 4'b0011;
            default:   byte_enable = 4'b1111;
        endcase
        if (!write_en) byte_enable = 4'b0000;
    end

endmodule
