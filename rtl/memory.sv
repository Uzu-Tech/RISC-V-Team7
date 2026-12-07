module memory
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  execute_data_t   executed_M,
    output writeback_data_t result_M,
    output logic            mem_result_ready
);
    logic [31:0] read_data, write_data, load_data, result_value;
    logic [3:0] byte_enable;

    data_mem u_data_mem (
        .clk         (clk),
        .byte_enable (byte_enable),
        .addr        (executed_M.alu_result),
        .write_data  (write_data),
        .read_data   (read_data)
    );

    load_store u_load_store (
        .mem_size    (executed_M.mem_size),
        .mem_signed  (executed_M.mem_signed),
        .read_data   (read_data),
        .store_data  (executed_M.store_data),
        .mem_write   (executed_M.mem_write && executed_M.valid && !rst),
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
