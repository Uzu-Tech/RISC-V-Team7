// Return address stack. Circular: pushing onto a full stack overwrites the oldest entry, and
// popping an empty one just gives a wrong prediction that Execute corrects.
module stack #(
    parameter int STACK_SIZE = 16                   // must be a power of 2
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        push,
    input  logic [31:0] data_in,
    input  logic        pop,                        // with push: replace the top

    output logic [31:0] data_out
);
    localparam int ADDR_WIDTH = $clog2(STACK_SIZE);

    logic [31:0]           array [STACK_SIZE];
    logic [ADDR_WIDTH-1:0] idx;
    logic [ADDR_WIDTH-1:0] next_idx;

    assign next_idx = idx + 1;
    assign data_out = array[idx];

    always_ff @(posedge clk) begin
        if (rst)
            idx <= ADDR_WIDTH'(STACK_SIZE - 1);     // so the first push goes to entry 0
        else if (push && pop)
            array[idx] <= data_in;
        else if (push) begin
            array[next_idx] <= data_in;
            idx <= next_idx;
        end
        else if (pop)
            idx <= idx - 1;
    end

endmodule
