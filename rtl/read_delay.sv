/* verilator lint_off UNUSEDSIGNAL */  // clk and rst are unused when CYCLES <= 1
module read_delay #(parameter int unsigned CYCLES = 1) (
    input  logic clk, rst, request,

    output logic ready
);
    if (CYCLES <= 1) begin : single_cycle
        assign ready = request;
    end else begin : multi_cycle
        localparam int WIDTH = $clog2(CYCLES);
        logic [WIDTH-1:0] elapsed;
        assign ready = request && elapsed == WIDTH'(CYCLES - 1);
        always_ff @(posedge clk) begin
            if (rst || !request || ready) elapsed <= '0;
            else elapsed <= elapsed + 1'b1;
        end
    end
endmodule
