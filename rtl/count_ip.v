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


    // Clock and Reset
    wire clk = s_axi_aclk;
    wire rst = ~s_axi_aresetn;

    // Internal registers
    reg [31:0] reg_ctrl, reg_cfg;
    reg start_d, busy, done_lvl;

    // Core signals
    wire core_done, ovf, out_we;
    wire [31:0] cycles, out_din;
    wire [13:0] in_addr, out_addr;

    // Start pulse and done control
    wire start_pulse = reg_ctrl[0] & ~start_d
                      & ~busy & ~done_lvl;

    always @(posedge clk) begin
        if (rst) begin
            start_d  <= 0;
            busy     <= 0;
            done_lvl <= 0;
        end else begin
            start_d <= reg_ctrl[0];

            if (start_pulse)
                busy <= 1;

            if (core_done) begin
                busy     <= 0;
                done_lvl <= 1;
            end else if (done_lvl && !reg_ctrl[0])
                done_lvl <= 0;
        end
    end

    // Core instance
    core u_core (
        .clk(clk),
        .rst(rst),
        .start(start_pulse),
        .invert(reg_cfg[0]),
        .done(core_done),
        .ovf(ovf),
        .cycles(cycles),
        .in_addr(in_addr),
        .in_data(bram_in_dout),
        .out_addr(out_addr),
        .out_din(out_din),
        .out_we(out_we)
    );

    // BRAM input
    assign bram_in_clk  = clk;
    assign bram_in_rst  = rst;
    assign bram_in_addr = {16'd0, in_addr, 2'b00};
    assign bram_in_en   = 1'b1;
    assign bram_in_we   = 4'h0;
    assign bram_in_din  = 32'd0;

    // BRAM output
    assign bram_out_clk  = clk;
    assign bram_out_rst  = rst;
    assign bram_out_addr = {16'd0, out_addr, 2'b00};
    assign bram_out_en   = out_we;
    assign bram_out_we   = {4{out_we}};
    assign bram_out_din  = out_din;

    // AXI response
    assign s_axi_bresp = 2'b00;
    assign s_axi_rresp = 2'b00;

    // AXI-Lite write channel
    always @(posedge clk) begin
        if (rst) begin
            reg_ctrl      <= 0;
            reg_cfg       <= 0;
            s_axi_awready <= 0;
            s_axi_wready  <= 0;
            s_axi_bvalid  <= 0;
        end else begin
            s_axi_awready <= 0;
            s_axi_wready  <= 0;

            if (s_axi_awvalid && s_axi_wvalid &&
                !s_axi_awready && !s_axi_bvalid) begin

                s_axi_awready <= 1;
                s_axi_wready  <= 1;
                s_axi_bvalid  <= 1;

                case (s_axi_awaddr[3:2])
                    2'd0: reg_ctrl <= s_axi_wdata;
                    2'd2: reg_cfg  <= s_axi_wdata;
                    default: ;
                endcase

            end else if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 0;
        end
    end

    // AXI-Lite read channel
    always @(posedge clk) begin
        if (rst) begin
            s_axi_arready <= 0;
            s_axi_rvalid  <= 0;
            s_axi_rdata   <= 0;
        end else begin
            s_axi_arready <= 0;

            if (s_axi_arvalid && !s_axi_arready &&
                !s_axi_rvalid) begin

                s_axi_arready <= 1;
                s_axi_rvalid  <= 1;

                case (s_axi_araddr[3:2])
                    2'd0: s_axi_rdata <= reg_ctrl;
                    2'd1: s_axi_rdata <= {30'd0, ovf, done_lvl};
                    2'd2: s_axi_rdata <= reg_cfg;
                    2'd3: s_axi_rdata <= cycles;
                endcase

            end else if (s_axi_rvalid && s_axi_rready)
                s_axi_rvalid <= 0;
        end
    end

endmodule
