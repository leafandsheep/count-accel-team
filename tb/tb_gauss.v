`timescale 1ns/1ps

module tb_gauss;

    reg clk = 0;
    reg rst;
    reg start;
    reg in_valid;
    reg [7:0] in_g;

    wire out_valid;
    wire [7:0] out_g;

    gauss_stage dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .in_valid(in_valid),
        .in_g(in_g),
        .out_valid(out_valid),
        .out_g(out_g)
    );

    always #5 clk = ~clk;

    reg [7:0] din [0:16383];
    reg [7:0] gold [0:16383];
    reg [7:0] got [0:16383];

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

            if (oc < 16384)
                got[oc] = out_g;

            oc = oc + 1;

        end
    end

    initial begin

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

        // 讀取輸入與答案
        $readmemh({"tb/data/", img,
                   "/gauss_in.hex"}, din);

        $readmemh({"tb/data/", img,
                   "/gauss_out.hex"}, gold);

        // 檢查答案檔
        for (i = 0; i < 16384; i = i + 1) begin

            if (^gold[i] === 1'bx) begin

                $display("答案檔沒讀到，index=%0d", i);

                $display("FAIL tb_gauss %s%s (missing data)",
                         img, suffix);

                $finish;

            end

        end

        rst = 1;
        start = 0;
        in_valid = 0;
        in_g = 0;

        repeat (3) @(negedge clk);

        rst = 0;
        start = 1;

        @(negedge clk);

        start = 0;
        i = 0;

        // 送入資料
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

        // 檢查數量
        if (oc != 16384) begin
            $display("輸出筆數 %0d，應為 16384", oc);
            errors = errors + 1;
        end

        // 比對結果
        for (i = 0; i < 16384; i = i + 1) begin

            if (got[i] !== gold[i]) begin

                errors = errors + 1;

                if (errors <= 5)
                    $display(
                        "index=%0d y=%0d x=%0d expected=%02h got=%02h",
                        i, i/128, i%128,
                        gold[i], got[i]
                    );

            end

        end

        if (errors == 0)
            $display("PASS tb_gauss %s%s", img, suffix);

        else
            $display("FAIL tb_gauss %s%s (%0d mismatches)",
                     img, suffix, errors);

        $finish;

    end

    initial begin
        #10_000_000;
        $display("FAIL tb_gauss %s%s (timeout)", img, suffix);
        $finish;
    end

endmodule
