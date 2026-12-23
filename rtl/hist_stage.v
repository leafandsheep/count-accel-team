// hist_stage.v —— H3 卡
// 規格：docs/specs/SPEC_H3_hist.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module hist_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        clr,
    output reg         clr_done,
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         done,
    output reg  [21:0] S_total,
    input  wire [7:0]  rd_addr,
    output wire [14:0] rd_data
);

    // TODO：照規格寫你的邏輯

endmodule
