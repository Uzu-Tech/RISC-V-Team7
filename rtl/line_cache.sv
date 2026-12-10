// The cache above holds its request steady until ready goes high.
module line_cache #(
    parameter int SETS = 512,
    parameter int LOOKUP_CYCLES = 12
) (
    input  logic         clk, rst, request, write_line, flush,
    input  logic [31:0]  addr,
    input  logic [127:0] write_data,
    input  logic         lower_ready,
    input  logic [127:0] lower_result,

    output logic         ready, flush_done, read_hit,
    output logic [127:0] read_data,
    output logic         lower_request, lower_write,
    output logic [31:0]  lower_addr,
    output logic [127:0] lower_data
);
    localparam int INDEX = $clog2(SETS);
    typedef enum logic [2:0] {
        LOOKUP,    // Wait for the tag lookup to complete.
        EVICT,     // Send a dirty victim to the next level.
        FETCH,     // Fetch a missing line for a read.
        TRANSFER,  // Return a line or accept a whole line from above.

        SCAN,      // Find the next dirty slot during a flush.
        CLEAN,     // Write the current dirty line and keep it cached.
        FINISHED   // Hold flush_done until the requester drops flush.
    } state_t;
    state_t state;

    logic [127:0] data [SETS][2];
    logic [31:INDEX+4] tags [SETS][2];
    logic [SETS-1:0][1:0] valid, dirty;
    logic [SETS-1:0] lru;
    logic [INDEX:0] cursor;
    logic scanning, way, hit0, hit1, lookup_done;
    logic [INDEX-1:0] index;
    logic [127:0] response;

    // The flush cursor selects a set and way even when there is no CPU request.
    assign scanning = state == SCAN || state == CLEAN;
    assign index = scanning ? cursor[INDEX:1] : addr[INDEX+3:4];
    assign hit0 = valid[index][0] && tags[index][0] == addr[31:INDEX+4];
    assign hit1 = valid[index][1] && tags[index][1] == addr[31:INDEX+4];
    always_comb begin
        if (scanning) way = cursor[0];
        else if (hit0 || hit1) way = hit1;
        else if (!valid[index][0]) way = 0;
        else if (!valid[index][1]) way = 1;
        else way = lru[index];
    end

    read_delay #(.CYCLES(LOOKUP_CYCLES)) delay_lookup (
        .clk, .rst, .request(request && state == LOOKUP && !flush), .ready(lookup_done)
    );

    // Use the victim address for writes and the requested address for fetches.
    assign lower_write = state == EVICT || state == CLEAN;
    assign lower_request = lower_write || state == FETCH;
    assign lower_addr = lower_write ? {tags[index][way], index, 4'b0} : addr;
    assign lower_data = data[index][way];
    assign ready = state == TRANSFER;
    assign read_data = response;
    assign flush_done = state == FINISHED;
    assign read_hit = lookup_done && !write_line && (hit0 || hit1);

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= LOOKUP;
            valid <= '0;
            dirty <= '0;
            lru <= '0;
            cursor <= 0;
        end else case (state)
            LOOKUP: begin
                if (flush) begin
                    cursor <= 0;
                    state <= SCAN;
                end else if (lookup_done) begin
                    if (hit0 || hit1) begin
                        response <= data[index][way];
                        state <= TRANSFER;
                    end else if (dirty[index][way]) state <= EVICT;
                    // A write supplies the whole line, so there is nothing to fetch.
                    else state <= write_line ? TRANSFER : FETCH;
                end
            end

            EVICT: if (lower_ready) state <= write_line ? TRANSFER : FETCH;
            FETCH: if (lower_ready) begin
                response <= lower_result;
                state <= TRANSFER;
            end
            TRANSFER: begin
                data[index][way] <= write_line ? write_data : response;
                tags[index][way] <= addr[31:INDEX+4];
                valid[index][way] <= 1;
                if (write_line || !(hit0 || hit1)) dirty[index][way] <= write_line;
                lru[index] <= !way;
                state <= LOOKUP;
            end

            SCAN, CLEAN: begin
                if (state == SCAN && dirty[index][way]) state <= CLEAN;
                else if (state == SCAN || lower_ready) begin
                    dirty[index][way] <= 0;
                    cursor <= cursor + 1'b1;
                    state <= (&cursor) ? FINISHED : SCAN;
                end
            end
            FINISHED: if (!flush) state <= LOOKUP;
            default: state <= LOOKUP;
        endcase
    end
endmodule
