`timescale 1ns/1ps

module tb_gray;

    // reg：由 Testbench 主動給值的訊號
    // wire：接收 gray_stage 輸出的訊號
    
    reg clk = 0;
    reg rst = 1;
    reg in_valid = 0;
    reg [31:0] in_rgb = 0;

    wire out_valid;
    wire [7:0] out_g;

    reg [31:0] din  [0:16383];  // 要傳進電路的 RGB
    reg [7:0]  gold [0:16383];  // 正確的灰階答案
    reg [7:0]  got  [0:16383];  // 電路實際算出的灰階

    string img;
    string name;

    integer i;
    integer count = 0;
    integer errors = 0;
    integer gaps;
    integer seed = 12345;

    reg [7:0] junk;

    // 連接灰階模組
    gray_stage dut (
        .clk(clk),
        .rst(rst),
        .in_valid(in_valid),
        .in_rgb(in_rgb),
        .out_valid(out_valid),
        .out_g(out_g)
    );

    // 產生 clock
    always #5 clk = ~clk;

    // 接收有效輸出
    always @(posedge clk) begin
        if (!rst && out_valid) begin
            if (count < 16384)        // 128 * 128 (長*寬)
                got[count] = out_g;

            count = count + 1;
        end
    end

    // 主要測試流程
    initial begin

        // 如果執行程式時沒有指定圖片，就預設使用 coins
        if (!$value$plusargs("IMG=%s", img))
            img = "coins";

        if (!$value$plusargs("GAPS=%d", gaps))
            gaps = 0;

        name = img;
        if (gaps == 1)
            name = {img, " (GAPS)"};

        // 讀取測資
        $readmemh({"tb/data/", img, "/gray_in.hex"}, din);
        $readmemh({"tb/data/", img, "/gray_out.hex"}, gold);

        // 檢查是否讀取成功
        for (i = 0; i < 16384; i = i + 1) begin
            if ((^gold[i]) === 1'bx ||                            // 如果資料裡面存在未知值 X，Reduction XOR 的結果就會是 X
                (^din[i]) === 1'bx) begin
                $display("FAIL tb_gray %s (read error)", name);
                $finish;
            end
        end

        // Reset
        repeat (3) @(posedge clk);
        @(negedge clk);
        rst = 0;

        // 餵入 16384 筆有效像素
        i = 0;

        while (i < 16384) begin  // 規格要求中間可能會有空拍
            @(negedge clk);

            // Case 1 : 空拍
            if (gaps == 1 &&
                ($unsigned($random(seed)) % 100) < 30) begin

                in_valid <= 0;
                in_rgb <= $random(seed);

            end

            // Case 2 : 正常輸入
            else begin

                in_valid <= 1;

                if (gaps == 1) begin
                    junk = $random(seed);
                    in_rgb <= {junk, din[i][23:0]};
                end
                else
                    in_rgb <= din[i];

                i = i + 1;

            end
        end

        // 停止輸入
        @(negedge clk);
        in_valid <= 0;

        // 等待剩餘的輸出
        repeat (32) @(posedge clk);
        #1;

        // 比對答案
        for (i = 0; i < 16384; i = i + 1) begin
            if (got[i] !== gold[i]) begin
                errors = errors + 1;

                if (errors <= 5)
                    $display("idx=%0d expected=%h got=%h",
                             i, gold[i], got[i]);
            end
        end

        // 檢查輸出數量
        if (count != 16384) begin
            errors = errors + 1;
            $display("Output count=%0d, expected=16384", count);
        end

        // 顯示結果
        if (errors == 0)
            $display("PASS tb_gray %s", name);
        else
            $display("FAIL tb_gray %s (%0d mismatches)", name, errors);

        $finish;  // $finish 會結束整個模擬

    end

    // 防止模擬無限執行
    initial begin
        #10000000;
        $display("FAIL tb_gray %s (timeout)", name);
        $finish;
    end

endmodule
