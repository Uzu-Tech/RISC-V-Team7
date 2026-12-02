module instr_mem #(
    parameter logic [31:0] BASE = 32'hBFC0_0000,
    parameter int          SIZE = 4096
) (
    input  logic [31:0] addr,
    output logic [31:0] instr
);
    logic [7:0] mem [0 : SIZE - 1] /*verilator public_flat_rd*/;
    logic [31:0] offset;

    assign offset = addr - BASE;
    assign instr = {mem[offset + 3], mem[offset + 2], mem[offset + 1], mem[offset]};

    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    initial begin
        string program_file;

        // Default: every word is a NOP
        for (int i = 0; i < SIZE; i += 4) begin
            mem[i]     = NOP[7:0];
            mem[i + 1] = NOP[15:8];
            mem[i + 2] = NOP[23:16];
            mem[i + 3] = NOP[31:24];
        end

        // Only overwrite if a program was supplied
        if ($value$plusargs("PROGRAM=%s", program_file))
            $readmemh(program_file, mem);
        else
            $display("instr_mem: no +PROGRAM given, memory filled with NOPs");
    end
    
endmodule
