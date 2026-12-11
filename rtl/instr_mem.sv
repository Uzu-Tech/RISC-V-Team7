module instr_mem
    import types::*;
#(
    parameter logic [31:0] BASE = INSTR_BASE,
    parameter int          SIZE = 1 << INSTR_ADDR_WIDTH
) (
    input  logic [31:0] addr,

    output logic [31:0] instr
);
    logic [7:0] mem [0 : SIZE - 1] /*verilator public_flat_rd*/;
    logic [31:0] offset;

    assign offset = addr - BASE;
    assign instr = {mem[offset + 3], mem[offset + 2], mem[offset + 1], mem[offset]};

    initial begin
        // program.hex (tb/doit.sh), or +PROGRAM=<file> in CMake builds. Plusargs sit behind
        // USE_PLUSARGS: Verilator aborts on them if the C++ never calls commandArgs().
        string program_file = "program.hex";
        
`ifdef USE_PLUSARGS
        void'($value$plusargs("PROGRAM=%s", program_file));
`endif

        // Default: every word is a NOP
        for (int i = 0; i < SIZE; i++) begin
            mem[i] = NO_OP[(i % 4)*8 +: 8];
        end

        if (file_exists(program_file))
            $readmemh(program_file, mem);
        else
            $display("instr_mem: %s not found, memory filled with NOPs", program_file);
    end
    
endmodule
