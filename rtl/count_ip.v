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

endmodule
