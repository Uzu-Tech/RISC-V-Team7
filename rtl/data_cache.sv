module data_cache #(
    parameter int unsigned L1_READ_CYCLES = 1,
    parameter bit OVERLAP_FIRST_WORD = 1,
    parameter bit WRITE_BACK = 0,
    parameter bit LINE_LINK = 0
) (
    input  logic         clk,
    input  logic         rst,
    input  logic         flush,
    input  logic [127:0] incoming_line,

    // Handle one instruction from the Memory stage at a time. Advance when done is high.
    input  logic         load_req,
    input  logic [31:0]  load_addr,
    input  logic [2:0]   load_bytes,
    input  logic         store_req,
    input  logic [31:0]  store_addr,
    input  logic [3:0]   store_byte_enable,
    input  logic [31:0]  store_data,

    input  logic         mem_read_ready,
    input  logic         mem_write_ready,
    input  logic [31:0]  mem_read_data,

    output logic         flush_done,
    output logic [127:0] outgoing_line,
    output logic         load_done,
    output logic [31:0]  load_data,
    output logic         store_done,
    output logic [31:0]  load_hits, load_misses, store_hits, store_misses,
    output logic         mem_read, mem_write,
    output logic [31:0]  mem_write_data,
    output logic [31:0]  mem_addr
);
    // Each set holds two lines. Each line holds 16 bytes.
    logic [15:0][7:0] data [0:127][0:1];
    logic [20:0]      tags [0:127][0:1];
    logic [127:0][1:0] valid, dirty;
    logic [127:0]      lru_way;

    typedef enum logic [2:0] {
        IDLE,       // Look up the first line of the CPU request.
        REFILL,     // Wait for the requested line from the next level.
        NEXT_LINE,  // Look up the second line of a split access.
        EVICT,      // Write back the dirty victim before refill.

        SCAN,       // Find the next dirty slot during a flush.
        CLEAN,      // Write the current dirty line and keep it cached.
        FINISHED    // Hold flush_done until the requester drops flush.
    } state_t;
    state_t state;

    // A set bit in byte_enable requests the byte at addr + that bit's index.
    typedef struct packed {
        logic             is_store;
        logic [31:0]      addr;
        logic [3:0]       byte_enable;
        logic [3:0][7:0]  write_data;
    } request_t;
    request_t request, saved_request;

    always_comb begin
        request = saved_request;
        if (state == IDLE) begin
            request.is_store = store_req;
            request.addr = store_req ? store_addr : load_addr;
            request.write_data = store_data;
            case (load_bytes)
                1:       request.byte_enable = 4'b0001;
                2:       request.byte_enable = 4'b0011;
                default: request.byte_enable = 4'b1111;
            endcase
            if (store_req) request.byte_enable = store_byte_enable;
        end
    end

    // Look up the line containing the first byte, or its neighbour on a split access.
    logic second_line;
    logic [31:4] line_number;
    logic [6:0] set_index;
    logic [20:0] tag;
    logic way0_hit, way1_hit, hit, hit_way, victim_way;

    assign line_number = request.addr[31:4] + 28'(second_line);
    logic [7:0] cursor;
    logic scanning;
    assign scanning = state == SCAN || state == CLEAN;
    assign flush_done = state == FINISHED;
    assign set_index = scanning ? cursor[7:1] : line_number[10:4];
    assign tag = line_number[31:11];
    assign way0_hit = valid[set_index][0] && tags[set_index][0] == tag;
    assign way1_hit = valid[set_index][1] && tags[set_index][1] == tag;
    assign hit = way0_hit || way1_hit;
    assign hit_way = way1_hit;

    always_comb begin
        if (scanning) victim_way = cursor[0];
        else if (!valid[set_index][0]) victim_way = 0;
        else if (!valid[set_index][1]) victim_way = 1;
        else                           victim_way = lru_way[set_index];
    end

    // At offset 15, a halfword uses positions 15 and 16. Bit 4 tells us
    // which line owns each byte. The low four bits select the byte in that line.
    logic [4:0] position [0:3];
    logic [3:0] lanes_here;
    logic [31:0] first_part;
    logic needs_second_line;

    for (genvar lane = 0; lane < 4; lane++) begin : gen_byte_position
        assign position[lane] = {1'b0, request.addr[3:0]} + 5'(lane);
        assign lanes_here[lane] = request.byte_enable[lane] && position[lane][4] == second_line;
    end
    assign needs_second_line = !second_line && lanes_here != request.byte_enable;

    // Lookup and refill timing.
    logic lookup, refill_needed, dirty_victim, line_done;
    logic [1:0] refill_word;
    logic [2:0][31:0] refill_data;
    logic last_refill_word;
    logic [15:0][7:0] refill_line, read_line;

    logic lookup_request;
    assign lookup_request = !rst && ((state == IDLE && (load_req || store_req)) || state == NEXT_LINE);
    read_delay #(.CYCLES(L1_READ_CYCLES)) u_lookup_delay (
        .clk, .rst, .request(lookup_request), .ready(lookup)
    );
    assign refill_needed = lookup && !hit && (!request.is_store || (WRITE_BACK && (|lanes_here)));
    assign dirty_victim = WRITE_BACK && valid[set_index][victim_way] && dirty[set_index][victim_way];
    assign last_refill_word = mem_read_ready && state == REFILL && (LINE_LINK || refill_word == 2'd3);
    assign line_done = (lookup && !refill_needed) || last_refill_word;
    assign load_done = line_done && !request.is_store && !needs_second_line;
    assign store_done = line_done && request.is_store && !needs_second_line;

    // Count each line lookup once. Refill cycles do not count as more lookups.
    always_ff @(posedge clk) begin
        if (rst) begin
            load_hits    <= '0;
            load_misses  <= '0;
            store_hits   <= '0;
            store_misses <= '0;
        end else if (lookup && (|lanes_here)) begin
            if (request.is_store) begin
                if (hit) store_hits <= store_hits + 1'b1;
                else     store_misses <= store_misses + 1'b1;
            end else begin
                if (hit) load_hits <= load_hits + 1'b1;
                else     load_misses <= load_misses + 1'b1;
            end
        end
    end

    // Use the arriving line for both the CPU response and the cache fill.
    // On the word link, the fourth word completes the line.
    always_comb begin
        refill_line = LINE_LINK ? incoming_line : {mem_read_data, refill_data};
        if (WRITE_BACK && request.is_store) begin
            for (int lane = 0; lane < 4; lane++)
                if (lanes_here[lane]) refill_line[position[lane][3:0]] = request.write_data[lane];
        end
    end
    assign read_line = last_refill_word ? refill_line : data[set_index][hit_way];

    always_comb begin
        load_data = second_line ? first_part : 32'b0;
        for (int lane = 0; lane < 4; lane++) begin
            if ((hit || last_refill_word) && lanes_here[lane])
                load_data[8*lane +: 8] = read_line[position[lane][3:0]];
        end
    end

    // When RAM responds in one cycle, the first word can arrive during tag lookup.
    assign mem_read = (OVERLAP_FIRST_WORD && refill_needed && !dirty_victim) || (!rst && state == REFILL);
    assign mem_write = !rst && (state == EVICT || state == CLEAN);
    assign outgoing_line = data[set_index][victim_way];
    assign mem_write_data = data[set_index][victim_way][4 * refill_word +: 4];
    always_comb begin
        // Evictions use the outgoing tag. Refills use the requested tag.
        if (mem_write) mem_addr = {tags[set_index][victim_way], set_index, refill_word, 2'b00};
        else if (state == REFILL) mem_addr = {line_number, refill_word, 2'b00};
        else if (request.is_store && !WRITE_BACK) mem_addr = request.addr;
        else mem_addr = {line_number, 4'b0000};
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            valid <= '0;
            dirty <= '0;
            lru_way <= '0;
            second_line <= 0;
        end else if (WRITE_BACK && state == IDLE && flush) begin
            cursor <= 0;
            refill_word <= 0;
            state <= SCAN;
        end else if (scanning) begin
            // Advance only after the slot is clean or its writeback completes.
            if (state == SCAN && dirty[set_index][victim_way]) state <= CLEAN;
            else if (state == SCAN || mem_write_ready) begin
                if (state == CLEAN) refill_word <= refill_word + 1'b1;
                if (state == SCAN || LINE_LINK || refill_word == 3) begin
                    dirty[set_index][victim_way] <= 0;
                    refill_word <= 0;
                    cursor <= cursor + 1'b1;
                    state <= (&cursor) ? FINISHED : SCAN;
                end
            end
        end else if (state == FINISHED && !flush) state <= IDLE;
        else if (refill_needed) begin
            if (state == IDLE) saved_request <= request;
            refill_word <= 0;
            if (mem_read_ready) begin
                refill_data[0] <= mem_read_data;
                refill_word <= 1;
            end
            state <= dirty_victim ? EVICT : REFILL;
        end else if (state == EVICT && mem_write_ready) begin
            refill_word <= refill_word + 1'b1;
            if (LINE_LINK || refill_word == 3) begin
                refill_word <= 0;
                state <= REFILL;
            end
        end else if (line_done) begin
            // Update the cache once per line, then finish or look up the next line.
            if (last_refill_word) begin
                data[set_index][victim_way]  <= refill_line;
                dirty[set_index][victim_way] <= WRITE_BACK && request.is_store;
                tags[set_index][victim_way]  <= tag;
                valid[set_index][victim_way] <= 1;
                lru_way[set_index]          <= !victim_way;
            end else if (hit && (|lanes_here)) begin
                lru_way[set_index] <= !hit_way;
                if (request.is_store) begin
                    dirty[set_index][hit_way] <= WRITE_BACK;
                    for (int lane = 0; lane < 4; lane++) begin
                        if (lanes_here[lane])
                            data[set_index][hit_way][position[lane][3:0]] <= request.write_data[lane];
                    end
                end
            end

            second_line <= needs_second_line;
            if (needs_second_line) begin
                if (state == IDLE) saved_request <= request;
                if (!request.is_store) first_part <= load_data;
                state <= NEXT_LINE;
            end else begin
                state <= IDLE;
            end
        end else if (mem_read_ready) begin
            refill_data[refill_word] <= mem_read_data;
            refill_word <= refill_word + 1'b1;
        end
    end
endmodule
