/* Standalone lag-one BCA demo (disabled).
module bca_lag1;
    bit clk, rst, pair_valid;
    logic [15:0] rs1, rs2;
    logic [31:0] result, pair_count;
    logic signed [47:0] wedge_sum;

    gprod2 product (.rs1(rs1), .rs2(rs2), .result(result));
    bca_accumulator accumulator (
        .clk(clk), .rst(rst), .pair_valid(pair_valid),
        .wedge($signed(result[31:16])), .wedge_sum(wedge_sum), .pair_count(pair_count)
    );

    task automatic tick();
        #1 clk = 1;
        #1 clk = 0;
    endtask

    initial begin
        string path, line, date;
        int file, sp_q, ftse_q;
        real sp_return, ftse_return, b_sp_ftse;

        if (!$value$plusargs("RETURNS=%s", path))
            path = "data/uci_istanbul_sp_ftse.csv";
        file = $fopen(path, "r");
        if (file == 0) $fatal(1, "Cannot open %s", path);
        if ($fgets(line, file) == 0) $fatal(1, "Empty CSV: %s", path);

        rst = 1;
        tick();
        rst = 0;
        while ($fgets(line, file) != 0) begin
            for (int i = 0; i < line.len(); i++)
                if (line[i] == ",") line[i] = " ";
            if ($sscanf(line, "%s %f %f %d %d", date,
                        sp_return, ftse_return, sp_q, ftse_q) != 5)
                $fatal(1, "Invalid daily observation: %s", line);
            if (sp_q < -127 || sp_q > 127 || ftse_q < -127 || ftse_q > 127)
                $fatal(1, "Quantized return outside [-127, 127]: %s", line);

            rs2 = {ftse_q[7:0], sp_q[7:0]};
            tick();           // rs1 holds the previous day, rs2 the current day.
            rs1 = rs2;
            pair_valid = 1;   // The first observation seeds rs1.
        end
        $fclose(file);

        if (pair_count == 0) $fatal(1, "At least two observations are required");
        b_sp_ftse = real'(wedge_sum) / (2.0 * real'(pair_count) * 1000.0 * 1000.0);
        $display("pairs=%0d wedge_sum=%0d B[SP,FTSE]=%0.12e (returns squared)",
                 pair_count, wedge_sum, b_sp_ftse);
        $finish;
    end
endmodule
*/
