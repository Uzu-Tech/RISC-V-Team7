module data_mem
    import types::*;
(
    input  logic        clk,
    input  logic [3:0]  byte_enable, // Bit i enables writing mem[addr + i]
    input  logic [31:0] addr,
    input  logic [31:0] write_data,

    output logic [31:0] read_data
);
    logic [7:0] mem [0:(1 << DATA_ADDR_WIDTH) - 1] /* verilator public_flat_rd */;

    initial begin
        // Loads "data.hex" from the working directory (tb/doit.sh flow), or +DATA=<file>
        // in CMake builds (see instr_mem for why plusargs are behind USE_PLUSARGS).
        // The file is the pdf program's input array, so it is loaded at DATA_LOAD_BASE.
        string data_file = "data.hex";
        
`ifdef USE_PLUSARGS
        void'($value$plusargs("DATA=%s", data_file));
`endif

        if (file_exists(data_file))
            $readmemh(data_file, mem, DATA_LOAD_BASE);
    end

    always_ff @(posedge clk) begin
        if (byte_enable[0]) mem[addr]     <= write_data[7:0];
        if (byte_enable[1]) mem[addr + 1] <= write_data[15:8];
        if (byte_enable[2]) mem[addr + 2] <= write_data[23:16];
        if (byte_enable[3]) mem[addr + 3] <= write_data[31:24];
    end

    always_comb begin
        read_data = {mem[addr + 3], mem[addr + 2], mem[addr + 1], mem[addr]};
    end

endmodule
