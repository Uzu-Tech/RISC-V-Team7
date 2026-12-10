module memory
    import types::*;
(
    input  logic            clk,
    input  logic            rst,
    input  execute_data_t   executed_data,

    output writeback_data_t wb_data
);
    logic [31:0] read_data, load_data;
    logic [3:0]  byte_enable;
    logic        is_load;

    assign is_load = executed_data.wb.result_src == RESULT_MEM;

    data_mem u_data_mem (
        .clk         (clk),
        .byte_enable (byte_enable),
        .addr        (executed_data.result),
        .write_data  (executed_data.store_data),    // Straight through: byte_enable picks the bytes.

        .read_data   (read_data)
    );

    load_store u_load_store (
        .ctrl        (executed_data.mem),
        .write_en    (executed_data.mem.write && executed_data.valid && !rst),
        .read_data   (read_data),

        .load_data   (load_data),
        .byte_enable (byte_enable)
    );

    // A bubble never writes, even if its control bits were left set.
    assign wb_data = '{
        valid:     executed_data.valid,
        pc:        executed_data.pc,
        value:     is_load ? load_data : executed_data.result,
        rd:        executed_data.wb.rd,
        reg_write: executed_data.wb.reg_write && executed_data.valid
    };

endmodule
