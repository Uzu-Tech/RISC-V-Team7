`include "types.sv"

// Port list matches the interface required by tb/doit.sh (see tb/verification.md).
module top
    import types::*;
#(
    parameter bit ENABLE_DATA_CACHE = 1,
    parameter int unsigned L1_READ_CYCLES = 1,
    parameter int unsigned MEMORY_READ_CYCLES = 1,
    parameter bit ENABLE_STORE_QUEUE = 0,
    parameter bit STORE_FORWARDING = 0,
    parameter bit WRITE_BACK = 0,
    parameter int CACHE_LEVELS = 1
) (
    input logic flush,
    output logic flush_done,
    input   logic        clk,
    input   logic        rst,
    /* verilator lint_off UNUSEDSIGNAL */
    input   logic        trigger,   // Not used: the F1 program starts its sequence automatically
    /* verilator lint_on UNUSEDSIGNAL */
    output  logic [31:0] a0
);
    logic [31:0] PC /* verilator public_flat_rd */;
    logic [31:0] instr_F, pc_D;
    logic        valid_D;
    instruction_t instr_D;
    logic [31:0] rs1_read_D, rs2_read_D;

    // Each pair carries one instruction before and after its pipeline register.
    decode_data_t decoded_D, decoded_E;
    execute_data_t executed_E, executed_M;
    writeback_data_t result_M, result_W;

    // The instruction in Write Back, which retires (its register write lands) on the next
    // clock edge. Only read by the testbenches and Vbuddy runner (include/cpu.hpp).
    logic        retire_valid /* verilator public_flat_rd */;
    logic [31:0] retire_pc    /* verilator public_flat_rd */;

    logic redirect, execute_redirect;
    logic [31:0] redirect_pc;
    logic stall_if, stall_id, flush_id, flush_ex;
    logic mem_result_ready, memory_wait;

    // A younger branch can redirect fetch when Execute is allowed to advance.
    assign redirect = execute_redirect && !memory_wait;

    // For perf counter
    logic load_use;
    logic branch_instr;

    fetch u_fetch (
        .clk         (clk),
        .rst         (rst),
        .stall_if    (stall_if || memory_wait),
        .redirect    (redirect),
        .redirect_pc (redirect_pc),

        .pc_F        (PC),
        .instr_F     (instr_F)
    );

    if_id u_if_id (
        .clk      (clk),
        .rst      (rst),
        .stall_id (stall_id || memory_wait),
        .flush_id (flush_id),

        .instr_F  (instr_F),
        .pc_F     (PC),

        .instr_D  (instr_D),
        .pc_D     (pc_D),
        .valid_D  (valid_D)
    );

    decode u_decode (
        .instr_D    (instr_D),
        .pc_D       (pc_D),
        .valid_D    (valid_D),
        .rs1_read_D (rs1_read_D),
        .rs2_read_D (rs2_read_D),
        .result_W   (result_W),
        .decoded_D  (decoded_D)
    );

    id_ex u_id_ex (
        .clk       (clk),
        .rst       (rst),
        .memory_wait (memory_wait),
        .result_W  (result_W),
        .flush_ex  (flush_ex),
        .decoded_D (decoded_D),
        .decoded_E (decoded_E)
    );

    execute u_execute (
        .decoded_E        (decoded_E),
        .result_M         (result_M),
        .result_W         (result_W),
        .mem_result_ready (mem_result_ready),
        .executed_E       (executed_E),
        .redirect         (execute_redirect),
        .redirect_pc      (redirect_pc)
    );

    ex_mem u_ex_mem (
        .clk        (clk),
        .rst        (rst),
        .memory_wait (memory_wait),
        .executed_E (executed_E),
        .executed_M (executed_M)
    );

    memory #(
        .ENABLE_DATA_CACHE  (ENABLE_DATA_CACHE),
        .ENABLE_STORE_QUEUE (ENABLE_STORE_QUEUE),
        .WRITE_BACK (WRITE_BACK), .CACHE_LEVELS(CACHE_LEVELS),
        .STORE_FORWARDING   (STORE_FORWARDING),
        .L1_READ_CYCLES     (L1_READ_CYCLES),
        .MEMORY_READ_CYCLES (MEMORY_READ_CYCLES)
    ) u_memory (
        .flush, .flush_done,
        .clk              (clk),
        .rst              (rst),
        .executed_M       (executed_M),
        .result_M         (result_M),
        .mem_result_ready (mem_result_ready),
        .memory_wait      (memory_wait)
    );

    mem_wb u_mem_wb (
        .clk      (clk),
        .rst      (rst),
        .result_M (result_M),
        .valid_M  (executed_M.valid && !memory_wait),
        .pc_M     (executed_M.pc),
        .result_W (result_W),
        .valid_W  (retire_valid),
        .pc_W     (retire_pc)
    );

    writeback u_writeback (
        .clk        (clk),
        .rst        (rst),
        .result_W   (result_W),
        .rs1_D      (instr_D.rs1),
        .rs2_D      (instr_D.rs2),
        .rs1_read_D (rs1_read_D),
        .rs2_read_D (rs2_read_D),
        .a0         (a0)
    );

    hazard_unit u_hazard_unit (
        // Use x0 for unused source fields so they cannot cause a load stall.
        .rs1_if_id         (decoded_D.uses_rs1 ? decoded_D.rs1 : 5'd0),
        .rs2_if_id         (decoded_D.uses_rs2 ? decoded_D.rs2 : 5'd0),
        .rsd_id_ex         (decoded_E.rd),
        .result_src        (decoded_E.result_src),
        .branch_mispredict (redirect),
        .stall_if          (stall_if),
        .stall_id          (stall_id),
        .flush_id          (flush_id),
        .flush_ex          (flush_ex),
        .load_use          (load_use)
    );

    // Every branch and jump, counted once as it resolves in Execute (where `redirect` comes from).
    // Bubbles, including flushed wrong-path instructions, have valid = 0.
    assign branch_instr = !memory_wait && decoded_E.valid && decoded_E.pc_src != PC_PLUS4;

    perf_counter u_perf_counter (
        .clk            (clk),
        .rst            (rst),
        .retired_instr  (retire_valid),
        .load_use_stall (load_use && !memory_wait),
        .branch_instr   (branch_instr),
        .mispredict     (redirect)
    );

endmodule
