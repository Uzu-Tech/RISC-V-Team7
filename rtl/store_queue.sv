module store_queue (
    input  logic        clk, rst,
    input  logic        push, pop,
    input  logic [31:0] store_addr, store_data,
    input  logic [3:0]  store_mask,
    input  logic [31:0] load_addr,

    output logic        has_space, pending,
    output logic [31:0] head_addr, head_data,
    output logic [3:0]  head_mask,
    output logic [3:0]  match_mask,
    output logic [31:0] match_data
);
    typedef struct packed {
        logic [31:0] addr, data;
        logic [3:0] mask;
    } entry_t;
    entry_t entries [0:3];
    logic [1:0] head, tail;
    logic [2:0] count;

    assign pending = count != 0;
    assign has_space = count < 4 || pop;
    assign {head_addr, head_data, head_mask} = entries[head];

    always_ff @(posedge clk) begin
        if (rst) begin
            head <= 0;
            tail <= 0;
            count <= 0;
        end else begin
            if (push) begin
                entries[tail] <= {store_addr, store_data, store_mask};
                tail <= tail + 1'b1;
            end
            if (pop) head <= head + 1'b1;
            if (push && !pop) count <= count + 1'b1;
            if (pop && !push) count <= count - 1'b1;
        end
    end

    // Walk oldest to newest so the last matching store wins separately for each byte.
    always_comb begin
        match_mask = '0;
        match_data = '0;
        for (int age = 0; age < 4; age++) begin
            entry_t entry;
            entry = entries[head + 2'(age)];
            for (int lane = 0; lane < 4; lane++) begin
                logic [31:0] offset;
                offset = load_addr + lane - entry.addr;
                if (age < int'(count) && offset < 4 && entry.mask[offset[1:0]]) begin
                    match_mask[lane] = 1;
                    match_data[8*lane +: 8] = entry.data[8*offset[1:0] +: 8];
                end
            end
        end
    end
endmodule
