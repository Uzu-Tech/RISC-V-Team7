module memory
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  execute_data_t   executed_M,
    output writeback_data_t result_M,
    output logic            mem_result_ready,
    output logic            memory_wait
);
    logic [31:0] read_data, write_data, load_data, result_value;
    logic [3:0] byte_enable;
    logic load_req, store_req, load_done, store_done;
    logic [31:0] mem_addr, mem_read_data, mem_write_data;
    logic [3:0] mem_byte_enable;
    logic unused_mem_read; // data_mem has an always-on read port.

    assign load_req = executed_M.valid && !rst && executed_M.result_src == RESULT_MEM;
    assign store_req = executed_M.valid && !rst && executed_M.mem_write;
    assign memory_wait = (load_req && !load_done) || (store_req && !store_done);

    data_cache u_data_cache (
        .clk               (clk),
        .rst               (rst),
        .load_req          (load_req),
        .load_addr         (executed_M.alu_result),
        .load_bytes        (3'd1 << executed_M.mem_size),
        .load_done         (load_done),
        .load_data         (read_data),
        .store_req         (store_req),
        .store_addr        (executed_M.alu_result),
        .store_byte_enable (byte_enable),
        .store_data        (write_data),
        .store_done        (store_done),
        .mem_read          (unused_mem_read),
        .mem_addr          (mem_addr),
        .mem_read_data     (mem_read_data),
        .mem_byte_enable   (mem_byte_enable),
        .mem_write_data    (mem_write_data)
    );

    data_mem u_data_mem (
        .clk         (clk),
        .byte_enable (mem_byte_enable),
        .addr        (mem_addr),
        .write_data  (mem_write_data),
        .read_data   (mem_read_data)
    );

    load_store u_load_store (
        .mem_size    (executed_M.mem_size),
        .mem_signed  (executed_M.mem_signed),
        .read_data   (read_data),
        .store_data  (executed_M.store_data),
        .mem_write   (store_req),
        .load_data   (load_data),
        .write_data  (write_data),
        .byte_enable (byte_enable)
    );

    always_comb begin
        case (executed_M.result_src)
            RESULT_MEM:    result_value = load_data;
            RESULT_PC4:    result_value = executed_M.pc + 32'd4;
            RESULT_IMM:    result_value = executed_M.imm;
            RESULT_PC_IMM: result_value = executed_M.pc + executed_M.imm;
            default:       result_value = executed_M.alu_result;
        endcase
    end

    // A bubble never writes, even if its control bits were left set.
    assign result_M = '{
        value:     result_value,
        rd:        executed_M.rd,
        reg_write: executed_M.reg_write && executed_M.valid
    };
    // A dependent instruction stalls for one cycle and forwards a load from Write Back.
    assign mem_result_ready = executed_M.result_src != RESULT_MEM;

endmodule
