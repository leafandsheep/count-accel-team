`timescale 1ns/1ps
module tb_ccl;
    reg clk = 0, rst = 1, start = 0, in_valid = 0, in_b = 0;
    reg [6:0] in_y = 0, in_x = 0;
    wire dbg_valid; wire [12:0] dbg_label;
    // 階段 1 用不到的輸出也要接線，不然實例化會報錯
    wire done, ovf; wire [12:0] n_lab, n_pair; wire [42:0] st_data; wire [25:0] pr_data;

    ccl_stage dut (.clk(clk), .rst(rst), .start(start), .in_valid(in_valid), .in_b(in_b),
        .in_y(in_y), .in_x(in_x), .st_addr(12'd0), .pr_addr(12'd0),
        .done(done), .n_lab(n_lab), .n_pair(n_pair), .ovf(ovf),
        .st_data(st_data), .pr_data(pr_data), .dbg_valid(dbg_valid), .dbg_label(dbg_label));

    always #5 clk = ~clk;                       // 週期 10 ns

    reg [0:0]  din  [0:16383];                  // 每格的 b
    reg [12:0] gold [0:16383];                  // 每格正確的號
    reg [12:0] got  [0:16383];                  // 收到的號
    integer oc = 0, i, err = 0, gaps, seed = 1; //oc是輸出幾個了 i 是輸入幾個了 gaps是要不要停拍
    string img;

    // 收集：只看 dbg_valid，不數拍子
    always @(posedge clk)
        if (dbg_valid) begin
            if (oc < 16384) got[oc] <= dbg_label;
            oc <= oc + 1;
        end

    initial begin
        if (!$value$plusargs("IMG=%s", img))  img = "ushape";
        if (!$value$plusargs("GAPS=%d", gaps)) gaps = 0;
        $readmemh({"tb/data/", img, "/ccl_in.hex"},         din);
        $readmemh({"tb/data/", img, "/ccl_out_labels.hex"}, gold);

        repeat (3) @(posedge clk);
        rst <= 0;
        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;

        for (i = 0; i < 16384; i = i + 1) begin
            // GAPS：每拍 30% 機率空拍
            while (gaps && ({$random(seed)} % 10 < 3)) begin
                in_valid <= 0;
                @(posedge clk);
            end
            // TODO ①：這一拍要送第 i 格。in_valid、in_b、in_y、in_x 各給什麼？
            in_valid <= 1;
            in_b <= din[i];
            in_x <= i&127;//末7位
            in_y <= i>>7;//取第八位開始
            @(posedge clk);
        end
        in_valid <= 0;
        repeat (32) @(posedge clk);

        if(oc!==16384) begin
            $display("收到 %0d 格，應為 16384", oc);
            err = err+1;
        end


        for (i = 0;i<16384;i=i+1)begin
            if(^gold[i]=== 1'bx) begin
                err = err+1; 
                if (err < 5)
                    $display("答案含有X");
                
                
            end
            else if(gold[i]!==got[i]) begin
                if (err < 5)
                    $display("第 %0d 格 (y=%0d, x=%0d)：期望 %0d，實際 %0d", i, i>>7, i&127, gold[i], got[i]);
                err=err+1;
            end
        end
        //err是總共幾個錯誤 不單純是比對相同 也要確認沒有多送


        // TODO ②：收到的筆數不是 16384 → err 加 1，並印出 oc

        // TODO ③：for 跑過 16384 格，got[i] 和 gold[i] 不一樣就 err 加 1；
        //         前 5 個錯印出 i、y、x、期望、實際（比較一律用 !==）

        if (err == 0) $display("PASS tb_ccl %s%s", img, gaps ? " (GAPS)" : "");
        else          $display("FAIL tb_ccl %s%s (%0d mismatches)", img, gaps ? " (GAPS)" : "", err);
        $finish;
    end

    initial begin #10_000_000; $display("FAIL tb_ccl %s (timeout)", img); $finish; end
endmodule