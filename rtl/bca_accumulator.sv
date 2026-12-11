// One window, one ordered component pair (i, j), one lag. Supply the signed high
// lane of GPROD2(x_t, x_{t+lag}) once per pair, on a rising clock edge.
// B[i,j] = wedge_sum / (2 * pair_count) in quantized units when count > 0.
module bca_accumulator (
    input  logic               clk,
    input  logic               rst,
    input  logic               pair_valid,
    input  logic signed [15:0] wedge,
    output logic signed [47:0] wedge_sum,
    output logic        [31:0] pair_count
);
    // A 48-bit sum fits any signed 16-bit wedge over up to 2^32 - 1 pairs.
    // Assert synchronous reset before each window, including a change of lag.
    always_ff @(posedge clk) begin
        if (rst) begin
            wedge_sum  <= '0;
            pair_count <= '0;
        end else if (pair_valid) begin
            wedge_sum  <= wedge_sum + 48'(wedge);
            pair_count <= pair_count + 32'd1;
        end
    end
endmodule
