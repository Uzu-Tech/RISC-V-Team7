/* verilator lint_off UNUSEDSIGNAL */  // Each cache configuration uses only some of these signals
// Memory stage: an optional data cache hierarchy (Ankit) in front of data_mem.
// memory_wait holds the pipeline while a load or store is still in progress.
module memory
    import types::*;
#(
    parameter bit          ENABLE_DATA_CACHE  = 1,
    parameter int unsigned L1_READ_CYCLES     = 1,
    parameter int unsigned MEMORY_READ_CYCLES = 1,
    parameter bit          ENABLE_STORE_QUEUE = 0,
    parameter bit          STORE_FORWARDING   = 0,
    parameter bit          WRITE_BACK         = 0,
    parameter int          CACHE_LEVELS       = 1
) (
    input  logic            clk,
    input  logic            rst,
    input  execute_data_t   executed_data,
    input  logic            flush,          // Write dirty lines back (write-back caches only)

    output writeback_data_t wb_data,
    output logic            memory_wait,
    output logic            flush_done
);
    logic [31:0] read_data, write_data, load_data;
    logic [3:0] byte_enable;
    logic load_req, store_req, load_done, store_done;
    logic [31:0] mem_addr, mem_read_data, mem_write_data;
    logic [3:0] mem_byte_enable;
    logic mem_read, mem_read_ready, mem_write_request, mem_write_ready;
    logic lookup_load, lookup_store, lookup_load_done, lookup_store_done;
    logic [31:0] lookup_data, ram_addr;
    logic ram_read_request;
    logic [31:0] load_hits    /* verilator public_flat_rd */;
    logic [31:0] load_misses  /* verilator public_flat_rd */;
    logic [31:0] store_hits   /* verilator public_flat_rd */;
    logic [31:0] store_misses /* verilator public_flat_rd */;

    assign load_req = executed_data.valid && !flush && !rst && executed_data.wb.result_src == RESULT_MEM;
    assign store_req = executed_data.valid && !flush && !rst && executed_data.mem.write;
    assign memory_wait = flush || (load_req && !load_done) || (store_req && !store_done);

    read_delay #(.CYCLES(MEMORY_READ_CYCLES)) u_memory_delay (
        .clk, .rst, .request(ram_read_request), .ready(mem_read_ready)
    );

    read_delay #(.CYCLES(MEMORY_READ_CYCLES)) u_write_delay (
        .clk, .rst, .request(mem_write_request), .ready(mem_write_ready)
    );

    localparam bit MULTILEVEL = WRITE_BACK && ENABLE_DATA_CACHE && CACHE_LEVELS > 1;
    logic l1_clean, cache_read_ready, cache_write_ready;
    logic lower_read_hit;
    logic [31:0] lower_read_hits /* verilator public_flat_rd */;
    always_ff @(posedge clk)
        if (rst) lower_read_hits <= 0;
        else if (lower_read_hit) lower_read_hits <= lower_read_hits + 1'b1;

    logic [127:0] incoming_line, outgoing_line;
    logic [31:0] ram_reads /* verilator public_flat_rd */;
    always_ff @(posedge clk)
        if (rst) ram_reads <= 0;
        else if (mem_read_ready) ram_reads <= ram_reads + 1'b1;

    if (!MULTILEVEL) begin : direct_link
        assign lower_read_hit = 0;
        assign incoming_line = 0;
        assign cache_read_ready = mem_read_ready;
        assign cache_write_ready = mem_write_ready;
        if (ENABLE_STORE_QUEUE && !(ENABLE_DATA_CACHE && WRITE_BACK)) begin : queue_flush
            assign flush_done = flush && !mem_write_request;
        end else begin : cache_flush
            assign flush_done = flush && (!(ENABLE_DATA_CACHE && WRITE_BACK) || l1_clean);
        end
    end
    logic evict_write;
    logic [31:0] evict_data;
    logic [31:0] ram_writes /* verilator public_flat_rd */;
    always_ff @(posedge clk) begin
        if (rst) ram_writes <= 0;
        else if (|mem_byte_enable) ram_writes <= ram_writes + 1'b1;
    end

    if (ENABLE_DATA_CACHE && WRITE_BACK) begin : write_back
        assign lookup_load = load_req;
        assign lookup_store = store_req;
        assign load_done = lookup_load_done;
        assign store_done = lookup_store_done;
        assign read_data = lookup_data;
        if (MULTILEVEL) begin : hierarchy
            localparam int LAST = CACHE_LEVELS - 1;
            logic request [0:LAST], write_line [0:LAST], ready [0:LAST], clean [0:LAST];
            logic [LAST-1:0] read_hits;
            logic [31:0] address [0:LAST];

            // Only one lower cache can satisfy a given refill.
            assign lower_read_hit = |read_hits;
            logic [127:0] payload [0:LAST], response [0:LAST];

            // Link zero connects L1 to L2. The last link goes to RAM.
            assign request[0] = mem_read || evict_write;
            assign write_line[0] = evict_write;
            assign address[0] = mem_addr;
            assign payload[0] = outgoing_line;
            assign incoming_line = response[0];
            assign cache_read_ready = ready[0] && mem_read;
            assign cache_write_ready = ready[0] && evict_write;

            // Start each flush after the level above has sent down its dirty lines.
            assign clean[0] = l1_clean;
            assign flush_done = clean[LAST];

            for (genvar i = 0; i < LAST; i++) begin : level
                line_cache #(
                    .SETS(i == 0 ? 512 : 2048),
                    .LOOKUP_CYCLES(i == 0 ? 12 : 36)
                ) cache (
                    .clk, .rst, .flush(flush && clean[i]), .flush_done(clean[i + 1]),
                    .read_hit(read_hits[i]),
                    .request(request[i]), .write_line(write_line[i]), .addr(address[i]),
                    .write_data(payload[i]), .read_data(response[i]), .ready(ready[i]),
                    .lower_request(request[i + 1]), .lower_write(write_line[i + 1]),
                    .lower_addr(address[i + 1]), .lower_data(payload[i + 1]),
                    .lower_ready(ready[i + 1]), .lower_result(response[i + 1])
                );
            end

            // Only the RAM link splits a line into four word transfers.
            logic [1:0] word_index;
            logic [2:0][31:0] first_words;

            assign ram_addr = {address[LAST][31:4], word_index, 2'b0};
            assign mem_write_data = payload[LAST][32 * word_index +: 32];
            assign ram_read_request = request[LAST] && !write_line[LAST];
            assign mem_write_request = request[LAST] && write_line[LAST];
            assign ready[LAST] = (mem_read_ready || mem_write_ready) && word_index == 3;
            assign response[LAST] = {mem_read_data, first_words};

            always_ff @(posedge clk) begin
                if (rst) word_index <= 0;
                else if (mem_read_ready || mem_write_ready) begin
                    if (mem_read_ready && word_index != 3) first_words[word_index] <= mem_read_data;
                    word_index <= word_index + 1'b1;
                end
            end
        end else begin : direct_ram
            assign ram_read_request = mem_read;
            assign ram_addr = mem_addr;
            assign mem_write_request = evict_write;
            assign mem_write_data = evict_data;
        end
        assign mem_byte_enable = {4{mem_write_ready}};
    end else if (ENABLE_STORE_QUEUE) begin : queued
        logic pending, has_space, fully_forwarded;
        logic [3:0] load_mask, match_mask, head_mask;
        logic [31:0] match_data, head_addr;
        store_queue u_queue (
            .clk, .rst, .push(store_done), .pop(mem_write_ready),
            .store_addr(executed_data.result), .store_data(write_data), .store_mask(byte_enable),
            .pending, .has_space, .head_addr, .head_data(mem_write_data), .head_mask,
            .load_addr(executed_data.result), .match_mask, .match_data
        );

        assign lookup_store = store_req && has_space;
        assign store_done = lookup_store_done;
        assign mem_write_request = pending && !rst;
        assign mem_byte_enable = mem_write_ready ? head_mask : '0;

        // RAM has one port. Drain older writes before reading, including cache refills.
        assign ram_read_request = mem_read && !pending;
        assign ram_addr = pending ? head_addr : mem_addr;

        always_comb begin
            case (executed_data.mem.size)
                BYTE:      load_mask = 4'b0001;
                HALF_WORD: load_mask = 4'b0011;
                default:   load_mask = 4'b1111;
            endcase
        end
        assign fully_forwarded = STORE_FORWARDING && (match_mask & load_mask) == load_mask;
        assign lookup_load = load_req && !fully_forwarded &&
                             (STORE_FORWARDING || (match_mask & load_mask) == 0);
        assign load_done = (load_req && fully_forwarded) || lookup_load_done;

        for (genvar lane = 0; lane < 4; lane++) begin : merge_bytes
            assign read_data[8*lane +: 8] = STORE_FORWARDING && match_mask[lane]
                                          ? match_data[8*lane +: 8] : lookup_data[8*lane +: 8];
        end
    end else begin : blocking
        logic store_sent;
        assign lookup_load = load_req;
        assign lookup_store = store_req && !store_sent;
        assign load_done = lookup_load_done;
        assign read_data = lookup_data;
        assign store_done = mem_write_ready;
        assign ram_read_request = mem_read;
        assign ram_addr = store_req ? executed_data.result : mem_addr;
        assign mem_byte_enable = mem_write_ready ? byte_enable : '0;
        assign mem_write_data = write_data;

        if (!ENABLE_DATA_CACHE || (L1_READ_CYCLES == 1 && MEMORY_READ_CYCLES == 1)) begin : direct_write
            assign store_sent = 0;
            assign mem_write_request = lookup_store_done;
        end else begin : write_after_lookup
            always_ff @(posedge clk) begin
                if (rst || mem_write_ready) store_sent <= 0;
                else if (lookup_store_done) store_sent <= 1;
            end
            assign mem_write_request = store_req && store_sent;
        end
    end

    if (ENABLE_DATA_CACHE) begin : cached
        data_cache #(
            .WRITE_BACK (WRITE_BACK), .LINE_LINK(MULTILEVEL),
            .L1_READ_CYCLES (L1_READ_CYCLES),
            .OVERLAP_FIRST_WORD (!MULTILEVEL && L1_READ_CYCLES == 1 && MEMORY_READ_CYCLES == 1)
        ) u_data_cache (
            .flush, .flush_done(l1_clean), .incoming_line, .outgoing_line,
            .clk               (clk),
            .rst               (rst),
            .load_req          (lookup_load),
            .load_addr         (executed_data.result),
            .load_bytes        (3'd1 << executed_data.mem.size),
            .load_done         (lookup_load_done),
            .load_data         (lookup_data),
            .store_req         (lookup_store),
            .store_addr        (executed_data.result),
            .store_byte_enable (byte_enable),
            .store_data        (write_data),
            .store_done        (lookup_store_done),
            .mem_read          (mem_read),
            .mem_read_ready    (cache_read_ready),
            .load_hits, .load_misses, .store_hits, .store_misses,
            .mem_write (evict_write), .mem_write_ready(cache_write_ready), .mem_write_data (evict_data),
            .mem_addr          (mem_addr),
            .mem_read_data     (mem_read_data)
        );
    end else begin : uncached
        assign mem_read = lookup_load;
        assign lookup_load_done = mem_read_ready;
        assign lookup_store_done = lookup_store;
        assign mem_addr = executed_data.result;
        assign lookup_data = mem_read_data;
        assign {load_hits, load_misses, store_hits, store_misses} = '0;
        assign l1_clean = 1'b1;     // Nothing to write back
    end

    data_mem u_data_mem (
        .clk         (clk),
        .byte_enable (mem_byte_enable),
        .addr        (ram_addr),
        .write_data  (mem_write_data),
        .read_data   (mem_read_data)
    );

    // Stores send store_data straight through: byte_enable picks the bytes.
    assign write_data = executed_data.store_data;

    load_store u_load_store (
        .ctrl        (executed_data.mem),
        .write_en    (store_req),
        .read_data   (read_data),

        .load_data   (load_data),
        .byte_enable (byte_enable)
    );

    // A bubble never writes, even if its control bits were left set.
    assign wb_data = '{
        valid:     executed_data.valid,
        pc:        executed_data.pc,
        value:     executed_data.wb.result_src == RESULT_MEM ? load_data : executed_data.result,
        rd:        executed_data.wb.rd,
        reg_write: executed_data.wb.reg_write && executed_data.valid
    };

endmodule
