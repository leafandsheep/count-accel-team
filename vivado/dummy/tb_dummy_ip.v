`timescale 1ns/1ps
module tb_dummy_ip;
    reg clk=0, rst_n=0;
    always #5 clk=~clk;

    // AXI-Lite：tb 扮演 PS
    reg  [3:0]  awaddr=0, araddr=0;
    reg  [31:0] wdata=0;
    reg  [3:0]  wstrb=4'hF;
    reg         awvalid=0, wvalid=0, bready=0, arvalid=0, rready=0;
    wire        awready, wready, bvalid, arready, rvalid;
    wire [1:0]  bresp, rresp;
    wire [31:0] rdata;

    task axi_write(input [3:0] a, input [31:0] d);
        begin
            @(posedge clk); awaddr <= a; wdata <= d; awvalid <= 1; wvalid <= 1; bready <= 1;
            @(posedge clk); while (!awready) @(posedge clk);
            awvalid <= 0; wvalid <= 0;
            while (!bvalid) @(posedge clk);
            @(posedge clk); bready <= 0;
        end
    endtask

    task axi_read(input [3:0] a, output [31:0] d);
        begin
            @(posedge clk); araddr <= a; arvalid <= 1; rready <= 1;
            @(posedge clk); while (!arready) @(posedge clk);
            arvalid <= 0;
            while (!rvalid) @(posedge clk);
            d = rdata;
            @(posedge clk); rready <= 0;
        end
    endtask

    // BRAM 模型：IP 送出來的線
    wire        bram_in_clk, bram_in_rst, bram_in_en;
    wire [31:0] bram_in_addr, bram_in_din;
    wire [3:0]  bram_in_we;
    wire        bram_out_clk, bram_out_rst, bram_out_en;
    wire [31:0] bram_out_addr, bram_out_din;
    wire [3:0]  bram_out_we;
    // tb 回給 IP 的線
    reg  [31:0] bram_in_dout=0, bram_out_dout=0;

    reg [31:0] mem_in  [0:16383];
    reg [31:0] mem_out [0:16383];
    integer i;
    initial begin
        for (i=0; i<16384; i=i+1) begin
            mem_in[i]=0;
            mem_out[i]=0;
        end
        mem_in[0]=32'h11223344;
        mem_in[16383]=32'h55667788;
    end

    always @(posedge clk) bram_in_dout <= mem_in[bram_in_addr[15:2]];   // 同步讀，晚一拍
    always @(posedge clk) if (bram_out_en && bram_out_we==4'hF) mem_out[bram_out_addr[15:2]] <= bram_out_din;

    count_ip dut(
        .s_axi_aclk(clk), .s_axi_aresetn(rst_n),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .bram_in_clk(bram_in_clk), .bram_in_rst(bram_in_rst), .bram_in_addr(bram_in_addr),
        .bram_in_en(bram_in_en), .bram_in_we(bram_in_we), .bram_in_din(bram_in_din), .bram_in_dout(bram_in_dout),
        .bram_out_clk(bram_out_clk), .bram_out_rst(bram_out_rst), .bram_out_addr(bram_out_addr),
        .bram_out_en(bram_out_en), .bram_out_we(bram_out_we), .bram_out_din(bram_out_din), .bram_out_dout(bram_out_dout)
    );

    reg [31:0] v=0;
    integer errors=0;   // 不符的筆數，只印前 5 筆
    integer k;
    reg [31:0] exp [0:12];   // BRAM_OUT 0~12 格的期望值（規格 §3-2）
    initial begin
        repeat (3) @(posedge clk);
        rst_n=1;

        // 第一次：CONFIG=1
        axi_write(4'h8, 32'd1);
        axi_write(4'h0, 32'd1);             // CTRL=1 → 開始
        while (v[0]==0) axi_read(4'h4, v);  // 輪詢 STATUS 直到 done
        if (v[1]!=0) begin
            errors=errors+1;
            if (errors<=5) $display("  不符：STATUS bit1(ovf) 期望 0 實際 1");
        end

        axi_read(4'hC, v);                  // CYCLES
        if (v!=32'd1000) begin
            errors=errors+1;
            if (errors<=5) $display("  不符：CYCLES 期望 %0d 實際 %0d", 1000, v);
        end

        axi_write(4'h0, 32'd0);             // CTRL=0 → done 要清掉
        axi_read(4'h4, v);
        if (v[0]!=0) begin
            errors=errors+1;
            if (errors<=5) $display("  不符：寫 CTRL=0 後 STATUS 期望 0 實際 %h", v);
        end

        // 比對 BRAM_OUT 13 格
        exp[0]=32'h00000002;  exp[1]=32'h00000001;  exp[2]=32'h0000006F;  exp[3]=32'h00000000;
        exp[4]=32'h00001860;  exp[5]=32'h0A7E0A77;  exp[6]=32'h0000073A;  exp[7]=32'h5A7E1445;
        exp[8]=32'h00010002;  exp[9]=32'hD0D00001;  exp[10]=32'h11223344; exp[11]=32'h55667788;
        exp[12]=32'd1;
        for (k=0; k<13; k=k+1) begin
            if (mem_out[k]!==exp[k]) begin
                errors=errors+1;
                if (errors<=5) $display("  不符：第一次 BRAM_OUT[%0d] 期望 %h 實際 %h", k, exp[k], mem_out[k]);
            end
        end

        // 第二次：CONFIG=0，證明握手後能再跑
        axi_write(4'h8, 32'd0);
        axi_write(4'h0, 32'd1);
        while (v[0]==0) axi_read(4'h4, v);
        if (v[1]!=0) begin
            errors=errors+1;
            if (errors<=5) $display("  不符：STATUS bit1(ovf) 期望 0 實際 1");
        end
        axi_write(4'h0, 32'd0);
        axi_read(4'h4, v);
        if (v[0]!=0) begin
            errors=errors+1;
            if (errors<=5) $display("  不符：第二次寫 CTRL=0 後 STATUS 期望 0 實際 %h", v);
        end
        exp[9]=32'hD0D00000;
        exp[12]=32'd2;
        for (k=0; k<13; k=k+1) begin
            if (mem_out[k]!==exp[k]) begin
                errors=errors+1;
                if (errors<=5) $display("  不符：第二次 BRAM_OUT[%0d] 期望 %h 實際 %h", k, exp[k], mem_out[k]);
            end
        end

        if (errors==0) $display("PASS tb_dummy_ip");
        else           $display("FAIL tb_dummy_ip (%0d mismatches)", errors);
        $finish;
    end

    // timeout：IP 壞掉時不會一直卡住
    initial begin
        repeat (10000) @(posedge clk);
        $display("FAIL tb_dummy_ip (timeout)");
        $finish;
    end

endmodule
