module keccak_round (
    input  logic [63:0] state [0:24],
    input  logic [4:0]  round_index,

    output logic [63:0] next_state [0:24]
);
    // FIPS 202 rotation amounts in row order
    localparam int ROTATION_OFFSETS [0:24] = '{
         0,  1, 62, 28, 27,
        36, 44,  6, 55, 20,
         3, 10, 43, 25, 39,
        41, 45, 15, 21,  8,
        18,  2, 61, 56, 14
    };
    // Lane 0 masks from FIPS 202 to break symmetry
    localparam logic [63:0] ROUND_CONSTANTS [0:23] = '{
        64'h0000000000000001, 64'h0000000000008082, 64'h800000000000808a,
        64'h8000000080008000, 64'h000000000000808b, 64'h0000000080000001,
        64'h8000000080008081, 64'h8000000000008009, 64'h000000000000008a,
        64'h0000000000000088, 64'h0000000080008009, 64'h000000008000000a,
        64'h000000008000808b, 64'h800000000000008b, 64'h8000000000008089,
        64'h8000000000008003, 64'h8000000000008002, 64'h8000000000000080,
        64'h000000000000800a, 64'h800000008000000a, 64'h8000000080008081,
        64'h8000000000008080, 64'h0000000080000001, 64'h8000000080008008
    };

    logic [63:0] column_summary [0:4], column_mask [0:4];
    logic [63:0] moved [0:4][0:4]; 
    logic [63:0] mixed [0:24];

    function automatic logic [63:0] rotate_left(input logic [63:0] value, input int shift);
        return (value << shift) | (value >> (64 - shift));
    endfunction

    // column XORs and neighbour masks for theta
    for (genvar x = 0; x < 5; x++) begin : theta
        localparam int LEFT_COLUMN  = (x + 4) % 5;
        localparam int RIGHT_COLUMN = (x + 1) % 5;

        assign column_summary[x] = state[x] ^ state[x + 5] ^ state[x + 10] ^ state[x + 15] ^ state[x + 20];
        assign column_mask[x] = column_summary[LEFT_COLUMN] ^ rotate_left(column_summary[RIGHT_COLUMN], 1);
    end

    for (genvar y = 0; y < 5; y++) begin : row
        for (genvar x = 0; x < 5; x++) begin : column
  
            localparam int LANE_INDEX = x + 5 * y;
          
            localparam int DEST_COLUMN = y;
            localparam int DEST_ROW = (2 * x + 3 * y) % 5;
            localparam int RIGHT_COLUMN = (x + 1) % 5;
            localparam int SECOND_RIGHT_COLUMN = (x + 2) % 5;
            logic [63:0] theta_lane, rotated_lane;
            logic [63:0] flip_mask;

            assign theta_lane = state[LANE_INDEX] ^ column_mask[x];                     // Theta
            assign rotated_lane = rotate_left(theta_lane, ROTATION_OFFSETS[LANE_INDEX]); // Rho
            assign moved[DEST_COLUMN][DEST_ROW] = rotated_lane;                        // Pi

            // chi flips a bit when its right neighbours are (0, 1)
            assign flip_mask = ~moved[RIGHT_COLUMN][y] & moved[SECOND_RIGHT_COLUMN][y];
            assign mixed[LANE_INDEX] = moved[x][y] ^ flip_mask;
        end
    end

    // iota applies the round constant to lane 0
    always_comb begin
        next_state = mixed;
        next_state[0] = mixed[0] ^ ROUND_CONSTANTS[round_index];
    end
endmodule
