/* verilator lint_off UNUSEDSIGNAL */
module bp_gshare
    import types::*;
#(
    parameter int TABLE_SIZE = 256,              // must be a power of 2
    parameter int HIST_LEN   = 8
)(  
    input  logic                 clk,
    input  logic                 rst,
    input  logic [31:0]          pred_pc,
    input  bp_update_t           update_data,

    output logic                 taken,
    output logic [BP_META_W-1:0] meta
);
    localparam int N = $clog2(TABLE_SIZE);

    typedef enum logic [1:0] {
        STRONGLY_NOT_TAKEN = 2'b00,
        WEAKLY_NOT_TAKEN   = 2'b01,
        WEAKLY_TAKEN       = 2'b10,
        STRONGLY_TAKEN     = 2'b11
    } counter_t;

    typedef struct packed {
        logic [BP_META_W-1 - N:0]   unused;
        logic [N-1:0]        index;               
    } meta_t;

    meta_t pred_meta;
    meta_t update_meta;

    counter_t branch_counters [TABLE_SIZE];
    logic [HIST_LEN-1:0] global_hist_reg;

    logic [N-1:0]     pred_idx, update_idx;
    counter_t         pred_counter, update_counter, next_counter;

    assign pred_idx         = pred_pc[N+1:2] ^ N'(global_hist_reg);
    assign pred_meta.index    = pred_idx;
    assign pred_meta.unused = '0;
    assign meta = pred_meta;

    assign update_meta = update_data.meta;

    assign pred_counter   = branch_counters[pred_idx];
    assign update_counter = branch_counters[update_meta.index];

    always_comb begin
        case (update_counter)
            STRONGLY_NOT_TAKEN: next_counter = update_data.taken ? WEAKLY_NOT_TAKEN : STRONGLY_NOT_TAKEN;
            WEAKLY_NOT_TAKEN:   next_counter = update_data.taken ? WEAKLY_TAKEN     : STRONGLY_NOT_TAKEN;
            WEAKLY_TAKEN:       next_counter = update_data.taken ? STRONGLY_TAKEN   : WEAKLY_NOT_TAKEN;
            STRONGLY_TAKEN:     next_counter = update_data.taken ? STRONGLY_TAKEN   : WEAKLY_TAKEN;
            default:            next_counter = WEAKLY_NOT_TAKEN;
        endcase
    end

    initial begin 
        for (int i = 0; i < TABLE_SIZE; i++) branch_counters[i] = WEAKLY_NOT_TAKEN;
        global_hist_reg = '0;
    end

    always_ff @(posedge clk) begin
        if (update_data.valid) begin
            branch_counters[update_meta.index] <= next_counter;
            global_hist_reg <= {global_hist_reg[HIST_LEN-2:0], update_data.taken};
        end
    end

    assign taken = (pred_counter == WEAKLY_TAKEN) || (pred_counter == STRONGLY_TAKEN);

endmodule
