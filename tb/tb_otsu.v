`timescale 1ns/1ps
module tb_otsu;

    reg clk =0;
    reg rst = 1;
    reg start = 0;
    reg [14:0] h_data;
    reg [14:0] h_mem [0:255];
    reg [21:0] s_mem [0:0];
    reg [7:0] t_gold[0:0];
    string img;

    wire [7:0] h_addr;
    wire [21:0] S_total;
    wire [7:0] t;
    wire [0:0] done; 

    always #5 clk =~clk;


    otsu_stage DUT(
        .clk(clk),.rst(rst),.start(start),.h_addr(h_addr),.h_data(h_data),.S_total(S_total),.t(t),.done(done)
    );

    always @(posedge clk)begin
        h_data <= h_mem[h_addr];//吐資料給otsu
    end

    assign S_total = s_mem[0];

    reg running_flag =0;
    integer cyc =0;
    integer v;

    always @(posedge clk)begin
        
        if(start ==1)begin
            running_flag<=1;
            cyc<=0;
        end
         
        if(done ==1) running_flag <=0; 
        if(running_flag ==1) cyc<=cyc+1;
    end

    // ── done 寬度、done 那拍的 t（每組 start 時清掉）──
    integer dcnt = 0;          // 這組 done 舉了幾拍
    reg [7:0] t_at_done;       // done 那拍的 t，拿來檢查之後有沒有變
    always @(posedge clk) begin
        if (start) dcnt <= 0;
        else if (done) begin dcnt <= dcnt + 1; t_at_done <= t; end
    end

    integer err = 0;           // 總共幾個 mismatch

    initial begin
        if (!$value$plusargs("IMG=%s", img)) img = "coins";
        $readmemh({"tb/data/", img, "/otsu_in.hex"},   h_mem);
        $readmemh({"tb/data/", img, "/otsu_in_S.hex"}, s_mem);
        $readmemh({"tb/data/", img, "/otsu_out.hex"},  t_gold);

        // 讀檔失敗：任一格是 X
        begin : read_check
            reg bad; bad = ((^t_gold[0]) === 1'bx) || ((^s_mem[0]) === 1'bx);
            for (v = 0; v < 256; v = v + 1) if ((^h_mem[v]) === 1'bx) bad = 1;
            if (bad) begin
                $display("答案檔沒讀到");
                $display("FAIL tb_otsu %0s (read error)", img);
                $finish;
            end
        end

        repeat (3) @(posedge clk);          // 整個模擬只 reset 這一次
        rst <= 0;

        // ── 第 1 組：照片 ──

        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;
        wait(done === 1'b1);
        @(posedge clk); #1;

        if (t !== t_gold[0]) begin err = err + 1; $display("FAIL %0s：t 期望 %0d，實際 %0d", img, t_gold[0], t); end
        else $display("PASS %0s：t = %0d", img, t);
        $display("  start→done = %0d cycles", cyc);
        if (cyc > 10000) begin err = err + 1; $display("  FAIL %0s：超過 10000 拍", img); end
        repeat (20) @(posedge clk); #1;
        if (t !== t_at_done) begin err = err + 1; $display("  FAIL %0s：done 後 t 變了（%0d → %0d）", img, t_at_done, t); end
        if (dcnt !== 1)      begin err = err + 1; $display("  FAIL %0s：done 舉了 %0d 拍（要剛好 1）", img, dcnt); end

        // ── A 組：單一亮度，測初值 ──
        for (v = 0; v < 256; v = v + 1) h_mem[v] = 0;
        h_mem[128] = 16384;
        s_mem[0] = 0;
        for (v = 0; v < 256; v = v + 1) s_mem[0] = s_mem[0] + v * h_mem[v];

        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;
        wait(done === 1'b1);
        @(posedge clk); #1;

        if (t !== 8'd0) begin err = err + 1; $display("FAIL A：t 期望 0，實際 %0d", t); end
        else $display("PASS A：t = %0d", t);
        $display("  start→done = %0d cycles", cyc);
        if (cyc > 10000) begin err = err + 1; $display("  FAIL A：超過 10000 拍"); end
        repeat (20) @(posedge clk); #1;
        if (t !== t_at_done) begin err = err + 1; $display("  FAIL A：done 後 t 變了（%0d → %0d）", t_at_done, t); end
        if (dcnt !== 1)      begin err = err + 1; $display("  FAIL A：done 舉了 %0d 拍（要剛好 1）", dcnt); end

        // ── B 組：兩座一樣高的山，測平手（嚴格 >） ──
        for (v = 0; v < 256; v = v + 1) h_mem[v] = 0;
        h_mem[10] = 8192;  h_mem[200] = 8192;
        s_mem[0] = 0;
        for (v = 0; v < 256; v = v + 1) s_mem[0] = s_mem[0] + v * h_mem[v];

        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;
        wait(done === 1'b1);
        @(posedge clk); #1;

        if (t !== 8'd10) begin err = err + 1; $display("FAIL B：t 期望 10，實際 %0d", t); end
        else $display("PASS B：t = %0d", t);
        $display("  start→done = %0d cycles", cyc);
        if (cyc > 10000) begin err = err + 1; $display("  FAIL B：超過 10000 拍"); end
        repeat (20) @(posedge clk); #1;
        if (t !== t_at_done) begin err = err + 1; $display("  FAIL B：done 後 t 變了（%0d → %0d）", t_at_done, t); end
        if (dcnt !== 1)      begin err = err + 1; $display("  FAIL B：done 舉了 %0d 拍（要剛好 1）", dcnt); end

        // ── C 組：最黑最白各一半，數字最大 ──
        for (v = 0; v < 256; v = v + 1) h_mem[v] = 0;
        h_mem[0] = 8192;  h_mem[255] = 8192;
        s_mem[0] = 0;
        for (v = 0; v < 256; v = v + 1) s_mem[0] = s_mem[0] + v * h_mem[v];

        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;
        wait(done === 1'b1);
        @(posedge clk); #1;

        if (t !== 8'd0) begin err = err + 1; $display("FAIL C：t 期望 0，實際 %0d", t); end
        else $display("PASS C：t = %0d", t);
        $display("  start→done = %0d cycles", cyc);
        if (cyc > 10000) begin err = err + 1; $display("  FAIL C：超過 10000 拍"); end
        repeat (20) @(posedge clk); #1;
        if (t !== t_at_done) begin err = err + 1; $display("  FAIL C：done 後 t 變了（%0d → %0d）", t_at_done, t); end
        if (dcnt !== 1)      begin err = err + 1; $display("  FAIL C：done 舉了 %0d 拍（要剛好 1）", dcnt); end

        // ── E 組：三座山，答案在中間，測截斷 ──
        for (v = 0; v < 256; v = v + 1) h_mem[v] = 0;
        h_mem[20] = 4000;  h_mem[100] = 8000;  h_mem[240] = 4384;
        s_mem[0] = 0;
        for (v = 0; v < 256; v = v + 1) s_mem[0] = s_mem[0] + v * h_mem[v];

        @(posedge clk) start <= 1;
        @(posedge clk) start <= 0;
        wait(done === 1'b1);
        @(posedge clk); #1;

        if (t !== 8'd100) begin err = err + 1; $display("FAIL E：t 期望 100，實際 %0d", t); end
        else $display("PASS E：t = %0d", t);
        $display("  start→done = %0d cycles", cyc);
        if (cyc > 10000) begin err = err + 1; $display("  FAIL E：超過 10000 拍"); end
        repeat (20) @(posedge clk); #1;
        if (t !== t_at_done) begin err = err + 1; $display("  FAIL E：done 後 t 變了（%0d → %0d）", t_at_done, t); end
        if (dcnt !== 1)      begin err = err + 1; $display("  FAIL E：done 舉了 %0d 拍（要剛好 1）", dcnt); end

        if (err == 0) $display("PASS tb_otsu %0s", img);
        else          $display("FAIL tb_otsu %0s (%0d mismatches)", img, err);
        $finish;
    end

    initial begin #10_000_000; $display("FAIL tb_otsu %0s (timeout)", img); $finish; end

endmodule
