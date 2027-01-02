// count_ip.v —— H8 卡
// 規格：docs/specs/SPEC_H8_count_ip.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module count_ip (
    // ---------------- AXI4-Lite slave ----------------
    input             s_axi_aclk,
    input             s_axi_aresetn,      // 低態 reset
    input      [3:0]  s_axi_awaddr,
    input             s_axi_awvalid,
    output reg        s_axi_awready,
    input      [31:0] s_axi_wdata,
    input      [3:0]  s_axi_wstrb,
    input             s_axi_wvalid,
    output reg        s_axi_wready,
    output     [1:0]  s_axi_bresp,
    output reg        s_axi_bvalid,
    input             s_axi_bready,
    input      [3:0]  s_axi_araddr,
    input             s_axi_arvalid,
    output reg        s_axi_arready,
    output reg [31:0] s_axi_rdata,
    output     [1:0]  s_axi_rresp,
    output reg        s_axi_rvalid,
    input             s_axi_rready,

    // ---------------- BRAM_IN（讀照片） ----------------
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN CLK", X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL" *)
    output            bram_in_clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN RST" *)
    output            bram_in_rst,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN ADDR" *)
    output     [31:0] bram_in_addr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN EN" *)
    output            bram_in_en,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN WE" *)
    output     [3:0]  bram_in_we,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN DIN" *)
    output     [31:0] bram_in_din,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_IN DOUT" *)
    input      [31:0] bram_in_dout,

    // ---------------- BRAM_OUT（寫結果） ----------------
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT CLK", X_INTERFACE_PARAMETER = "MASTER_TYPE BRAM_CTRL" *)
    output            bram_out_clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT RST" *)
    output            bram_out_rst,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT ADDR" *)
    output     [31:0] bram_out_addr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT EN" *)
    output            bram_out_en,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT WE" *)
    output     [3:0]  bram_out_we,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT DIN" *)
    output     [31:0] bram_out_din,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_OUT DOUT" *)
    input      [31:0] bram_out_dout
);

    // TODO：照規格寫你的邏輯


    reg [31:0] ctrl,cfig,cycle;
    reg [0:0] busy,done;
    wire [31:0] status = {30'd0, 1'b0, done};//bit1 ovf 假 IP 永遠 0，bit0 done
    assign s_axi_bresp=0 ;
    assign s_axi_rresp=0 ;
    always @(posedge s_axi_aclk) begin
        if(!s_axi_aresetn)begin
            s_axi_awready<=0;
            s_axi_wready<=0;
            s_axi_bvalid<=0;
            ctrl<=0;
            cfig<=0;
        end
        else begin
            s_axi_awready<=0;
            s_axi_wready<=0;
            if(s_axi_awvalid&&s_axi_wvalid&&!(s_axi_awready)&&!(s_axi_bvalid))begin
                s_axi_wready<=1;
                s_axi_awready<=1;
                s_axi_bvalid<=1;
                
                if(s_axi_awaddr[3:2]==2'b00) begin
                    ctrl<=s_axi_wdata;
                end
                if(s_axi_awaddr[3:2]==2'b10) begin
                    cfig<=s_axi_wdata;
                end
            end
            if(s_axi_bready&&s_axi_bvalid)begin
                s_axi_bvalid<=0;
            end
        end
    end

    always @(posedge s_axi_aclk) begin
        if(!s_axi_aresetn)begin
            s_axi_arready<=0;
            s_axi_rvalid<=0;
            s_axi_rdata<=0;
        end
        
        else begin
            s_axi_arready<=0;
            
            if (s_axi_arvalid&&!(s_axi_arready)&&!(s_axi_rvalid))begin
                s_axi_rvalid<=1;
                s_axi_arready<=1;
                

                if(s_axi_araddr[3:2]==2'b01) begin
                s_axi_rdata<=status;
                end
                if(s_axi_araddr[3:2]==2'b11) begin
                    s_axi_rdata<=cycle;
                end
                if(s_axi_araddr[3:2]==2'b00) begin
                s_axi_rdata<=ctrl;
                end
                if(s_axi_araddr[3:2]==2'b10) begin
                    s_axi_rdata<=cfig;
                end
            end
            else if(s_axi_rready&&s_axi_rvalid)begin
                s_axi_rvalid<=0;
            end
        
        end
    end

    reg[0:0] ctrl_0;//前一拍
    reg [9:0] cnt;//數到1000用
    reg [31:0] run_cnt;//第幾次執行（寫進 BRAM_OUT 第 12 格）
    reg [31:0] in_first,in_last;//BRAM_IN 第 0 格、第 16383 格讀回來的值

    always @(posedge s_axi_aclk) begin
        if(!s_axi_aresetn)begin
            ctrl_0<=0;    
            busy<=0;
            cnt<=0;
            done<=0;
            cycle<=0;
            run_cnt<=0;
        end
        else begin
             ctrl_0<=ctrl[0];
             if(busy) cnt<=cnt+1;
             if(ctrl_0==0&&ctrl[0]==1&&!done&&!busy)begin
                busy<=1;
                run_cnt<=run_cnt+1;
             end
             if(cnt==1000)begin
                done<=1;
                cnt<=0;
                busy<=0;
                cycle<=1000;
             end
             if(done&&ctrl[0]==0) done<=0;
        end

    end

    assign bram_out_en = busy && cnt>=987&&cnt<=999;//寫 BRAM_OUT 的 13 拍（987~999）
    assign bram_out_we = bram_out_en ? 4'b1111 : 4'b0000;//4 個 byte 都寫
    wire [13:0]k = cnt-987;
    assign bram_out_addr = {16'd0,k[13:0],2'b00};

    reg [31:0] din;//依 k 選要寫進 BRAM_OUT 的值（規格 §3-2 表）
    always @(*) begin
        case(k)
            14'd0:  din = 32'h00000002;        //n_lab
            14'd1:  din = 32'h00000001;        //n_pair
            14'd2:  din = 32'h0000006F;        //t
            14'd3:  din = 32'h00000000;        //保留
            14'd4:  din = 32'h00001860;        //第 1 號面積
            14'd5:  din = 32'h0A7E0A77;        //第 1 號 bbox
            14'd6:  din = 32'h0000073A;        //第 2 號面積
            14'd7:  din = 32'h5A7E1445;        //第 2 號 bbox
            14'd8:  din = 32'h00010002;        //等價對 (1,2)
            14'd9:  din = 32'hD0D00000 | {31'd0, cfig[0]};
            14'd10: din = in_first;            //BRAM_IN 第 0 格
            14'd11: din = in_last;             //BRAM_IN 第 16383 格
            14'd12: din = run_cnt;
            default: din = 32'h00000000;
        endcase
    end
    assign bram_out_din = din;

    assign bram_in_en = busy && (cnt==4||cnt==5);//cnt=4 讀第 0 格、cnt=5 讀第 16383 格
    assign bram_in_addr = (cnt==4) ? 32'd0 : {16'd0,14'd16383,2'b00};
    assign bram_in_we = 4'b0000;//只讀不寫
    assign bram_in_din = 32'd0; 
    assign bram_in_clk = s_axi_aclk;
    assign bram_out_clk = s_axi_aclk;
    assign bram_in_rst = ~s_axi_aresetn;
    assign bram_out_rst = ~s_axi_aresetn;

    //同步讀：cnt=4 送第 0 格位址 → cnt=5 資料在 dout；cnt=5 送第 16383 格 → cnt=6 資料在 dout
    always @(posedge s_axi_aclk) begin
        if(!s_axi_aresetn)begin
            in_first<=0;
            in_last<=0;
        end
        else begin
            if(busy&&cnt==5) in_first<=bram_in_dout;
            if(busy&&cnt==6) in_last<=bram_in_dout;
        end
    end


endmodule
