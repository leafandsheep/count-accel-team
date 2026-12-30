`timescale 1ns/1ps
module tb_ccl;
    reg clk = 0, rst = 1, start = 0, in_valid = 0, in_b = 0;
    reg [6:0] in_y = 0, in_x = 0;
    wire dbg_valid; wire [12:0] dbg_label;
    // 階段 1 用不到的輸出也要接線，不然實例化會報錯
    wire done, ovf; wire [12:0] n_lab, n_pair; wire [42:0] st_data; wire [25:0] pr_data;

    always #5 clk = ~clk;                       // 週期 10 ns

    reg [0:0]  din  [0:16383];                  // 每格的 b
    reg [12:0] gold [0:16383];                  // 每格正確的號
    reg [12:0] got  [0:16383];                  // 收到的號
    integer oc = 0, i, err = 0, gaps, seed = 1; //oc是輸出幾個了 i 是輸入幾個了 gaps是要不要停拍
    string img;
    reg  [11:0] st_addr = 0;          // tb 扮演 PS，自己給位址
    reg  [42:0] st_gold  [0:4095];    // 每個號的正確統計
    reg  [12:0] cnt_gold [0:1];       // [0] = n_lab 答案，[1] = n_pair 答案

    reg  [11:0] pr_addr = 0;
    reg  [25:0] pr_gold  [0:4095];
    reg  [0:0]  ovf_gold [0:0];

    ccl_stage dut (.clk(clk), .rst(rst), .start(start), .in_valid(in_valid), .in_b(in_b),
        .in_y(in_y), .in_x(in_x), .st_addr(st_addr), .pr_addr(pr_addr),
        .done(done), .n_lab(n_lab), .n_pair(n_pair), .ovf(ovf),
        .st_data(st_data), .pr_data(pr_data), .dbg_valid(dbg_valid), .dbg_label(dbg_label));

    // done 監看：數總共舉了幾拍；餵資料途中就舉 → 記下來
    // done 那拍順便拍下 n_lab、n_pair、ovf：合約說它們「done 後有效」，要比的是 done 當下的值
    integer dc = 0, feeding = 0, early = 0;
    reg [12:0] n_lab_d, n_pair_d; reg ovf_d;
    always @(posedge clk)
        if (done) begin
            dc <= dc + 1;
            if (feeding) early <= 1;
            n_lab_d <= n_lab; n_pair_d <= n_pair; ovf_d <= ovf;
        end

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
        $readmemh({"tb/data/", img, "/ccl_out_stats.hex"}, st_gold);
        $readmemh({"tb/data/", img, "/ccl_out_cnt.hex"},   cnt_gold);
        $readmemh({"tb/data/", img, "/ccl_out_pairs.hex"}, pr_gold);
        $readmemh({"tb/data/", img, "/ccl_out_ovf.hex"},   ovf_gold);

        repeat (3) @(posedge clk);
        rst <= 0;
        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;

        feeding = 1;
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
        feeding = 0;

        // 等 done：wait 是「等到條件成立為止」，不會跟時脈邊緣搶先後
        wait (done === 1'b1);
        repeat (32) @(posedge clk);          // 多等幾拍，確認 done 沒有再舉
        if (dc !== 1) begin
            $display("done 舉了 %0d 拍，應為 1 拍", dc);
            err = err+1;
        end
        if (early) begin
            $display("done 在資料還沒餵完時就舉了");
            err = err+1;
        end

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

        if(n_lab_d!==cnt_gold[0])begin
            err = err+1;
            $display("n_lab=期望 %0d，實際 %0d", cnt_gold[0],n_lab_d);
        end

        for (i = 0; i < cnt_gold[0]; i = i + 1) begin
            st_addr <= i;
            @(posedge clk); #1;
            
            if(st_data!==st_gold[i])begin
                if(err<5) $display("號碼 %0d 期望 %0h，實際 %0h",i+1,st_gold[i],st_data);
                err= err+1;
            end
        end

        // 等價對：筆數、ovf、逐筆內容
        if(n_pair_d!==cnt_gold[1])begin
            err = err+1;
            $display("n_pair：期望 %0d，實際 %0d", cnt_gold[1], n_pair_d);
        end
        if(ovf_d!==ovf_gold[0])begin
            err = err+1;
            $display("ovf：期望 %0d，實際 %0d", ovf_gold[0], ovf_d);
        end

        for (i = 0; i < cnt_gold[1]; i = i + 1) begin
            pr_addr <= i;
            @(posedge clk); #1;

            if(pr_data!==pr_gold[i])begin
                if(err<5) $display("第 %0d 筆等價對 期望 %0h，實際 %0h", i, pr_gold[i], pr_data);
                err= err+1;
            end
        end

        if (err == 0) $display("PASS tb_ccl %s%s", img, gaps ? " (GAPS)" : "");
        else          $display("FAIL tb_ccl %s%s (%0d mismatches)", img, gaps ? " (GAPS)" : "", err);
        $finish;
    end

    initial begin #10_000_000; $display("FAIL tb_ccl %s (timeout)", img); $finish; end
endmodule