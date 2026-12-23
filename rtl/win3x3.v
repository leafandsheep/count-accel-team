// win3x3.v —— H2 卡
// 規格：docs/specs/SPEC_H2_win3x3_gauss.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module win3x3 (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire        in_valid,
    input  wire [7:0]  in_g,
    output reg         out_valid,
    output reg  [71:0] out_win,
    output reg         out_border
);

    // TODO：照規格寫你的邏輯

endmodule
