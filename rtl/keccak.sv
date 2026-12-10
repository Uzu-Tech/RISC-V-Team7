module keccak
    import types::*;
(
    input  logic         clk,
    input  logic         rst,
    input  logic         valid,
    input  keccak_op_t   op,
    input  logic [31:0]  index,
    input  logic [31:0]  write_word,

    output logic [31:0]  read_word,
    output logic         stall
);
 
    logic [1:0][31:0] state [0:24];
    logic [63:0] next_state [0:24];
    logic [4:0] lane, round_count, round_index;
    logic high_word, word_in_range;
    logic clear_state, write_state_word, save_round;
    logic run_permutation, last_round;
    logic [31:0] word_result;

    assign lane = index[5:1];
    assign high_word = index[0];
    assign word_in_range = index < 50;
    assign read_word = word_in_range ? state[lane][high_word] : '0;
    assign word_result = op == KECCAK_XOR ? read_word ^ write_word : write_word;

    assign run_permutation = valid && op == KECCAK_PERMUTE;
    assign round_index = run_permutation ? round_count : index[4:0];
    assign last_round = round_count == 5'd23;
    assign stall = run_permutation && !last_round;

    assign clear_state = rst || (valid && op == KECCAK_CLEAR);
    assign write_state_word = valid && word_in_range && (op inside {KECCAK_WRITE, KECCAK_XOR});
    assign save_round = run_permutation || (valid && op == KECCAK_ROUND && index < 24);

    keccak_round u_round (
        .state       (state),
        .round_index (round_index),
        .next_state  (next_state)
    );

    always_ff @(posedge clk) begin
        if (clear_state)
            state <= '{default: '0};
        else if (write_state_word)
            state[lane][high_word] <= word_result;
        else if (save_round)
            state <= next_state;
    end

    // KPERM returns the counter to zero after round 23.
    always_ff @(posedge clk) begin
        if (rst)
            round_count <= '0;
        else if (run_permutation)
            round_count <= last_round ? 5'd0 : round_count + 5'd1;
    end
endmodule
