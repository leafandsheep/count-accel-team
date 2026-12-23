// binarize_stage.v —— H5 卡
// 規格：docs/specs/SPEC_H5_binarize.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module binarize_stage (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire [7:0] t,
    input  wire       invert,
    input  wire       in_valid,
    input  wire [7:0] in_g,
    output reg        out_valid,
    output reg        out_b,
    output reg  [6:0] out_y,
    output reg  [6:0] out_x
);

    // TODO：照規格寫你的邏輯

endmodule
