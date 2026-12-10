/* verilator lint_off UNUSEDSIGNAL */  // trigger: the F1 program starts its sequence automatically
`include "types.sv"

module top
    import types::*;
#(
    // Branch predictor in Fetch, by name (see branch_predictor.sv). The CMake build sets it
    // with `make ... BP=<name>`; the tb/doit.sh flow uses this default.
    parameter string BP_TYPE = "not_taken",

    // Data cache (see memory.sv). The default is a three-level write-back cache.
    parameter bit          ENABLE_DATA_CACHE  = 1,
    parameter int unsigned L1_READ_CYCLES     = 1,
    parameter int unsigned MEMORY_READ_CYCLES = 1,
    parameter bit          ENABLE_STORE_QUEUE = 0,
    parameter bit          STORE_FORWARDING   = 0,
    parameter bit          WRITE_BACK         = 1,
    parameter int          CACHE_LEVELS       = 3
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        trigger,    // Not used: the F1 program starts its sequence automatically
    input  logic        flush,      // Write dirty cache lines back to memory (write-back only)

    output logic [31:0] a0,
    output logic        flush_done
);
    // Each pair is one instruction before and after its pipeline register.
    fetch_data_t     fetch_data_F,    fetch_data_D;
    decode_data_t    decoded_data_D,  decoded_data_E;
    execute_data_t   executed_data_E, executed_data_M;
    writeback_data_t wb_data_M,       wb_data_W;

    // Execute -> Fetch
    redirect_t  redirect;
    bp_update_t bp_update;

    // Hazard control
    logic stall_if, stall_id, stall_ex, stall_mem, flush_id, flush_ex, flush_wb, load_use;
    logic memory_wait, execute_busy;

    // Debugging signals, read by the testbenches and Vbuddy runner (include/cpu.hpp).
    logic [31:0] pc           /* verilator public_flat_rd */;  // Fetch PC
    logic        retire_valid /* verilator public_flat_rd */;  // Instruction in Write Back retires
    logic [31:0] retire_pc    /* verilator public_flat_rd */;  // on the next clock edge.

    assign pc           = fetch_data_F.pc;
    assign retire_valid = wb_data_W.valid;
    assign retire_pc    = wb_data_W.pc;

    // ----- Fetch -----

    fetch #(.BP_TYPE(BP_TYPE)) u_fetch (
        .clk        (clk),
        .rst        (rst),
        .stall_if   (stall_if),
        .redirect   (redirect),
        .bp_update  (bp_update),

        .fetch_data (fetch_data_F)
    );

    pipe_reg #(.T(fetch_data_t)) u_if_id (
        .clk   (clk),
        .rst   (rst),
        .stall (stall_id),
        .flush (flush_id),          // Wrong path
        .d     (fetch_data_F),

        .q     (fetch_data_D)
    );

    // ----- Decode (also holds the register file, written by Write Back) -----

    decode u_decode (
        .clk          (clk),
        .rst          (rst),
        .fetched_data (fetch_data_D),
        .wb_data      (wb_data_W),

        .decoded_data (decoded_data_D),
        .a0           (a0)
    );

    // While Execute is held, Write Back keeps draining, so its result would no longer be
    // forwarded when Execute resumes. Save it into the held instruction instead.
    decode_data_t id_ex_d;
    always_comb begin
        id_ex_d = decoded_data_D;
        if (stall_ex) begin
            id_ex_d = decoded_data_E;
            if (writes_reg(wb_data_W, decoded_data_E.rs1.addr)) id_ex_d.rs1.value = wb_data_W.value;
            if (writes_reg(wb_data_W, decoded_data_E.rs2.addr)) id_ex_d.rs2.value = wb_data_W.value;
        end
    end

    pipe_reg #(.T(decode_data_t)) u_id_ex (
        .clk   (clk),
        .rst   (rst),
        .stall (1'b0),              // Held through id_ex_d, above
        .flush (flush_ex),          // Load-use bubble or wrong path
        .d     (id_ex_d),

        .q     (decoded_data_E)
    );

    // ----- Execute -----

    execute u_execute (
        .clk           (clk),
        .rst           (rst),
        .decoded_data  (decoded_data_E),
        .mem_wait      (memory_wait),
        .wb_data_M     (wb_data_M),
        .wb_data_W     (wb_data_W),

        .executed_data (executed_data_E),
        .redirect      (redirect),
        .bp_update     (bp_update),
        .busy          (execute_busy)
    );

    pipe_reg #(.T(execute_data_t)) u_ex_mem (
        .clk   (clk),
        .rst   (rst),
        .stall (stall_mem),
        .flush (1'b0),
        .d     (executed_data_E),

        .q     (executed_data_M)
    );

    // ----- Memory -----

    memory #(
        .ENABLE_DATA_CACHE  (ENABLE_DATA_CACHE),
        .L1_READ_CYCLES     (L1_READ_CYCLES),
        .MEMORY_READ_CYCLES (MEMORY_READ_CYCLES),
        .ENABLE_STORE_QUEUE (ENABLE_STORE_QUEUE),
        .STORE_FORWARDING   (STORE_FORWARDING),
        .WRITE_BACK         (WRITE_BACK),
        .CACHE_LEVELS       (CACHE_LEVELS)
    ) u_memory (
        .clk           (clk),
        .rst           (rst),
        .executed_data (executed_data_M),
        .flush         (flush),

        .wb_data       (wb_data_M),
        .memory_wait   (memory_wait),
        .flush_done    (flush_done)
    );

    pipe_reg #(.T(writeback_data_t)) u_mem_wb (
        .clk   (clk),
        .rst   (rst),
        .stall (1'b0),
        .flush (flush_wb),          // Memory has nothing finished to pass on
        .d     (wb_data_M),

        .q     (wb_data_W)
    );

    // ----- Hazards -----

    hazard_unit u_hazard_unit (
        .decoded_D (decoded_data_D),
        .decoded_E (decoded_data_E),
        .redirect    (redirect),
        .memory_wait  (memory_wait),
        .execute_busy (execute_busy),

        .stall_if    (stall_if),
        .stall_id    (stall_id),
        .stall_ex    (stall_ex),
        .stall_mem   (stall_mem),
        .flush_id    (flush_id),
        .flush_ex    (flush_ex),
        .flush_wb    (flush_wb),
        .load_use    (load_use)
    );

    // ----- Performance counters -----

    logic branch_instr;
    assign branch_instr = decoded_data_E.valid && !stall_ex && decoded_data_E.ex.pc_src != PC_PLUS4;

    perf_counter u_perf_counter (
        .clk            (clk),
        .rst            (rst),
        .retired_instr  (retire_valid),
        .branch_instr   (branch_instr),
        .mispredict     (redirect.valid),
        .load_use_stall (load_use)
    );

endmodule
