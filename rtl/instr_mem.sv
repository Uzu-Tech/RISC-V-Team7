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
        string program_file;

        // Default: every word is a NOP
        for (int i = 0; i < SIZE; i++) begin
            mem[i] = NO_OP[(i % 4)*8 +: 8];
        end

        // Only overwrite if a program was supplied
        if ($value$plusargs("PROGRAM=%s", program_file))
            $readmemh(program_file, mem);
        else
            $display("instr_mem: no +PROGRAM given, memory filled with NOPs");
    end
    
endmodule
