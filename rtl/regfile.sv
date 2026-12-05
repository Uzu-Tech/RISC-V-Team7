module regfile (
    input logic         clk,

    input logic [4:0]   read_addr1,
    input logic [4:0]   read_addr2,
    input logic [4:0]   write_addr,

    input logic         write_en,
    input logic [31:0]  write_data,

    output logic [31:0] read_data1,
    output logic [31:0] read_data2,

    output logic [31:0] a0          // x10, exposed for the testbench / Vbuddy
);
    logic [31:0] registers [31:0] /*verilator public_flat_rd*/;

    assign read_data1 = (read_addr1 != '0) ? registers[read_addr1] : '0;
    assign read_data2 = (read_addr2 != '0) ? registers[read_addr2] : '0;
    assign a0 = registers[10];

    always_ff @(posedge clk) begin
        if (write_addr != '0 && write_en) begin
            registers[write_addr] <= write_data;
        end
    end

endmodule
