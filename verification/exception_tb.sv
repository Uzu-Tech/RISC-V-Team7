module exception_tb;
    import types::*;

    logic clk = 0;
    logic rst = 1;
    logic [31:0] mcause, t4, t5;

    always #5 clk = ~clk;
    top dut (.clk, .rst, .trigger(1'b0), .a0(mcause));
    assign t4 = dut.u_writeback.u_regfile.registers[29];
    assign t5 = dut.u_writeback.u_regfile.registers[30];

    // Load the CPU's little-endian instruction memory without an external program file.
    task automatic put(input int unsigned offset, input logic [31:0] instruction);
        for (int byte_index = 0; byte_index < 4; byte_index++) begin
            dut.u_fetch.u_instr_mem.mem[offset + byte_index] = instruction[8*byte_index +: 8];
        end
    endtask

    task automatic check_case(
        input string name,
        input logic [31:0] instruction, expected_cause, expected_t4
    );
        rst = 1;
        @(negedge clk);
        put('h18, instruction);
        rst = 0;

        // The final jump reaches Write Back after the CSR read has updated a0.
        repeat (30) begin
            @(negedge clk);
            if (dut.retire_valid && dut.retire_pc == INSTR_BASE + 32'h24) begin
                if (mcause !== expected_cause || t4 !== expected_t4 || t5 !== 32'h7fffffff) begin
                    $fatal(1, "%s: mcause=%0d (expected %0d), t4=0x%08x (expected 0x%08x), next ADD=0x%08x",
                           name, mcause, expected_cause, t4, expected_t4, t5);
                end
                $display("%s: mcause=%0d, t4=0x%08x, next ADD=0x%08x", name, mcause, t4, t5);
                return;
            end
        end
        $fatal(1, "%s timed out at fetch PC 0x%08x", name, dut.PC);
    endtask

    initial begin
        @(negedge clk);
        put('h00, 32'h800002b7); // lui t0, 0x80000 (INT_MIN)
        put('h04, 32'hfff00313); // li t1, -1
        put('h08, 32'h00100393); // li t2, 1
        put('h0c, 32'hfff2ce13); // xori t3, t0, -1 (INT_MAX)
        put('h10, 32'h05500e93); // li t4, 85 (destination sentinel)
        put('h14, 32'h00000f13); // li t5, 0
        put('h1c, 32'h000e0f33); // add t5, t3, zero (valid instruction after each case)
        put('h20, 32'h34202573); // csrr a0, mcause
        put('h24, 32'h0000006f); // j .

        check_case("Illegal instruction", 32'h0000006b, 2, 85);
        check_case("Signed ADD overflow", 32'h007e0eb3, 24, 85);  // INT_MAX + 1
        check_case("Signed ADDI overflow", 32'hfff28e93, 24, 85); // INT_MIN - 1
        check_case("Signed SUB overflow", 32'h406e0eb3, 24, 85);  // INT_MAX - (-1)
        check_case("ADD at signed limit", 32'h000e0eb3, 0, 32'h7fffffff);
        check_case("Unsupported DIV with zero divisor", 32'h020e4eb3, 2, 85);
        $finish;
    end
endmodule
