// core.v —— H7 卡
// 規格：docs/specs/SPEC_H7_core.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module core (
    input             clk,
    input             rst,          // 同步、高態
    input             start,        // 1 拍脈衝（count_ip 把 CTRL.start 的 0→1 轉成脈衝）
    input             invert,       // CONFIG bit0：0 亮物體、1 暗物體
    output reg        done,         // 1 拍脈衝：BRAM_OUT 已全部寫完
    output            ovf,          // 等價對溢位（直接接 ccl 的 ovf）
    output reg [31:0] cycles,       // start 到 done 的拍數
    // BRAM_IN（照片，只讀；word 位址，同步讀：位址這拍給、資料下一拍出）
    output     [13:0] in_addr,
    input      [31:0] in_data,
    // BRAM_OUT（結果，只寫；word 位址）
    output reg [13:0] out_addr,
    output reg [31:0] out_din,
    output reg        out_we
);

    // TODO：照規格寫你的邏輯

endmodule
