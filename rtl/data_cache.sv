module data_cache (
    input  logic        clk,
    input  logic        rst,

    // One Memory-stage instruction at a time. Advance on the edge with done high.
    input  logic        load_req,
    input  logic [31:0] load_addr,
    input  logic [2:0]  load_bytes,
    output logic        load_done,
    output logic [31:0] load_data,

    input  logic        store_req,
    input  logic [31:0] store_addr,
    input  logic [3:0]  store_byte_enable,
    input  logic [31:0] store_data,
    output logic        store_done,

    output logic        mem_read,
    output logic [31:0] mem_addr,
    input  logic [31:0] mem_read_data,
    output logic [3:0]  mem_byte_enable,
    output logic [31:0] mem_write_data
);
    // Each set holds two lines. Each line holds 16 bytes.
    logic [15:0][7:0] data [0:127][0:1];
    logic [20:0]      tags [0:127][0:1];
    logic [127:0][1:0] valid;
    logic [127:0]      lru_way;

    typedef enum logic [1:0] {IDLE, REFILL, NEXT_LINE} state_t;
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
    assign set_index = line_number[10:4];
    assign tag = line_number[31:11];
    assign way0_hit = valid[set_index][0] && tags[set_index][0] == tag;
    assign way1_hit = valid[set_index][1] && tags[set_index][1] == tag;
    assign hit = way0_hit || way1_hit;
    assign hit_way = way1_hit;

    always_comb begin
        if      (!valid[set_index][0]) victim_way = 0;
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

    logic lookup, load_miss, line_done;
    logic [1:0] refill_word;
    logic [2:0][31:0] refill_data;
    logic last_refill_word;
    logic [15:0][7:0] refill_line, read_line;

    assign lookup = !rst && ((state == IDLE && (load_req || store_req)) || state == NEXT_LINE);
    assign load_miss = lookup && !request.is_store && !hit;
    assign last_refill_word = !rst && state == REFILL && refill_word == 2'd3;
    assign line_done = (lookup && !load_miss) || last_refill_word;
    assign load_done = line_done && !request.is_store && !needs_second_line;
    assign store_done = line_done && request.is_store && !needs_second_line;

    // Use the fourth word directly for both the response and the cache fill.
    assign refill_line = {mem_read_data, refill_data};
    assign read_line = last_refill_word ? refill_line : data[set_index][hit_way];

    always_comb begin
        load_data = second_line ? first_part : 32'b0;
        for (int lane = 0; lane < 4; lane++) begin
            if ((hit || last_refill_word) && lanes_here[lane])
                load_data[8*lane +: 8] = read_line[position[lane][3:0]];
        end
    end

    //A refill reads four aligned words. A store writes once at its original byte address.
    //data_mem reads combinationally. Present word zero during tag lookup so
    //a miss can capture it on the same edge. A hit ignores the backing data.
    assign mem_read = load_miss || (!rst && state == REFILL);
    always_comb begin
        if (state == REFILL)       mem_addr = {line_number, refill_word, 2'b00};
        else if (request.is_store) mem_addr = request.addr;
        else                       mem_addr = {line_number, 4'b0000};
    end
    assign mem_write_data = request.write_data;
    assign mem_byte_enable = store_done ? request.byte_enable : 4'b0000;

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            valid <= '0;
            lru_way <= '0;
            second_line <= 0;
        end else if (load_miss) begin
            if (state == IDLE) saved_request <= request;
            refill_data[0] <= mem_read_data;
            refill_word <= 2'd1;
            state <= REFILL;
        end else if (line_done) begin
            if (last_refill_word) begin
                data[set_index][victim_way]  <= refill_line;
                tags[set_index][victim_way]  <= tag;
                valid[set_index][victim_way] <= 1;
                lru_way[set_index]          <= !victim_way;
            end else if (hit && (|lanes_here)) begin
                lru_way[set_index] <= !hit_way;
                if (request.is_store) begin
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
        end else if (mem_read) begin
            refill_data[refill_word] <= mem_read_data;
            refill_word <= refill_word + 1'b1;
        end
    end
endmodule
