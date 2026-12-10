module divide
    import types::*;
(
    input  logic        clk,
    input  logic        rst,
    input  logic        start,
    input  logic [2:0]  funct3,
    input  logic [31:0] a,
    input  logic [31:0] b,
    output logic        done,
    output logic [31:0] result
);
    logic [5:0] steps_left;
    logic [31:0] divisor_magnitude;
    logic [31:0] partial_remainder;
    logic [31:0] quotient;
    logic return_remainder, negate_result;

    logic signed_operands, dividend_negative, divisor_negative, remainder_op;
    logic [32:0] shifted_remainder, trial_remainder;
    logic divisor_fits;
    logic [31:0] selected_result;

    assign signed_operands = funct3 == FUNCT3_DIV || funct3 == FUNCT3_REM;
    assign dividend_negative = signed_operands && a[31];
    assign divisor_negative = signed_operands && b[31];
    assign remainder_op = funct3 == FUNCT3_REM || funct3 == FUNCT3_REMU;

    // The quotient register shifts out dividend magnitude bits and shifts in quotient bits.
    assign shifted_remainder = {partial_remainder, quotient[31]};
    assign trial_remainder = shifted_remainder - {1'b0, divisor_magnitude};
    assign divisor_fits = !trial_remainder[32];

    assign selected_result = return_remainder ? partial_remainder : quotient;
    assign result = negate_result ? -selected_result : selected_result;

    always_ff @(posedge clk) begin
        if (rst) begin
            steps_left        <= '0;
            divisor_magnitude <= '0;
            partial_remainder <= '0;
            quotient          <= '0;
            return_remainder  <= 1'b0;
            negate_result     <= 1'b0;
            done              <= 1'b0;
        end 
        else begin
            done <= 1'b0;
            if (steps_left != 6'd0) begin
                partial_remainder <= divisor_fits ? trial_remainder[31:0] : shifted_remainder[31:0];
                quotient          <= {quotient[30:0], divisor_fits};
                steps_left        <= steps_left - 6'd1;
                done              <= steps_left == 6'd1;
            end 
            else if (start) begin
                return_remainder <= remainder_op;
                if (b == 32'b0) begin
                    quotient          <= '1;
                    partial_remainder <= a;
                    negate_result     <= 1'b0;
                    done              <= 1'b1;
                end 
                else begin
                    divisor_magnitude <= divisor_negative ? -b : b;
                    quotient          <= dividend_negative ? -a : a;
                    partial_remainder <= '0;
                    negate_result     <= remainder_op
                        ? dividend_negative
                        : (dividend_negative ^ divisor_negative);
                    steps_left        <= 6'd32;
                end
            end
        end
    end
endmodule
