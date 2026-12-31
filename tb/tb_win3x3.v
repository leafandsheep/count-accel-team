`timescale 1ns/1ps

module tb_win3x3;

    reg clk = 0;
    reg rst;
    reg start;
    reg in_valid;
    reg [7:0] in_g;

    wire out_valid;
    wire [71:0] out_win;
    wire out_border;

    win3x3 dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .in_valid(in_valid),
        .in_g(in_g),
        .out_valid(out_valid),
        .out_win(out_win),
        .out_border(out_border)
    );

    always #5 clk = ~clk;

    reg [7:0] din [0:16383];
    reg [71:0] gold [0:16383];
    reg goldb [0:16383];

    reg [71:0] got [0:16383];
    reg gotb [0:16383];

    integer i;
    integer oc = 0;
    integer errors = 0;
    integer seed = 123;
    integer gaps;
    integer extra;

    string img;
    string suffix;

    // 收集輸出
    always @(posedge clk) begin
        if (out_valid) begin

            if (oc < 16384) begin
                got[oc] = out_win;
                gotb[oc] = out_border;
            end

            oc = oc + 1;

        end
    end

    initial begin

        // 讀取參數
        if (!$value$plusargs("IMG=%s", img))
            img = "coins";

        if (!$value$plusargs("GAPS=%d", gaps))
            gaps = 0;

        if (!$value$plusargs("EXTRA=%d", extra))
            extra = 0;

        if (gaps)
            suffix = " (GAPS)";
        else
            suffix = "";

        // 讀取測資
        $readmemh({"tb/data/", img,
                   "/win3x3_in.hex"}, din);

        $readmemh({"tb/data/", img,
                   "/win3x3_out.hex"}, gold);

        $readmemh({"tb/data/", img,
                   "/win3x3_out_border.hex"}, goldb);

        // 檢查答案檔是否讀取成功
        for (i = 0; i < 16384; i = i + 1) begin

            if ((^gold[i] === 1'bx) ||
                (goldb[i] === 1'bx)) begin

                $display("答案檔沒讀到，index=%0d", i);
                $display("FAIL tb_win3x3 %s%s (missing data)",
                         img, suffix);
                $finish;

            end

        end

        // 初始化
        rst = 1;
        start = 0;
        in_valid = 0;
        in_g = 0;

        repeat (3) @(negedge clk);

        rst = 0;
        start = 1;

        @(negedge clk);

        start = 0;

        // 送入資料
        i = 0;

        while (i < 16513 + extra) begin

            if (gaps &&
                ($unsigned($random(seed)) % 10 < 3)) begin

                in_valid = 0;

            end

            else begin

                in_valid = 1;

                if (i < 16384)
                    in_g = din[i];

                else if (i < 16513)
                    in_g = 0;

                else
                    in_g = $random(seed);

                i = i + 1;

            end

            @(negedge clk);

        end

        in_valid = 0;

        repeat (30) @(negedge clk);

        // 檢查輸出數量
        if (oc != 16384) begin
            $display("輸出筆數 %0d，應為 16384", oc);
            errors = errors + 1;
        end

        // 比對每筆資料
        for (i = 0; i < 16384; i = i + 1) begin

            if ((gotb[i] !== goldb[i]) ||

                (goldb[i] == 1'b1 &&
                 got[i][39:32] !== gold[i][39:32]) ||

                (goldb[i] == 1'b0 &&
                 got[i] !== gold[i])) begin

                errors = errors + 1;

                if (errors <= 5)
                    $display(
                        "index=%0d y=%0d x=%0d expected=%018h b=%b got=%018h b=%b",
                        i, i/128, i%128,
                        gold[i], goldb[i],
                        got[i], gotb[i]
                    );

            end

        end

        // 顯示結果
        if (errors == 0)
            $display("PASS tb_win3x3 %s%s", img, suffix);

        else
            $display("FAIL tb_win3x3 %s%s (%0d mismatches)",
                     img, suffix, errors);

        $finish;

    end

    // Timeout
    initial begin
        #10_000_000;
        $display("FAIL tb_win3x3 %s%s (timeout)", img, suffix);
        $finish;
    end

endmodule
