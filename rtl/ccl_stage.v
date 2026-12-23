// ccl_stage.v —— H6 卡
// 規格：(H6 規格待補)
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module ccl_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,       // 1 拍脈衝：清編號、n_pair、ovf、內部狀態（第二趟開始給）
    input  wire        in_valid,
    input  wire        in_b,
    input  wire [6:0]  in_y,
    input  wire [6:0]  in_x,
    input  wire [11:0] st_addr,     // 讀統計表：給 L−1 → 下一拍 st_data 是第 L 號
    input  wire [11:0] pr_addr,     // 讀等價對：給 i → 下一拍 pr_data 是第 i 筆
    output reg         done,        // 1 拍脈衝：第 16384 筆處理完且內部佇列清空
    output reg  [12:0] n_lab,       // 暫時號碼個數（done 後有效）
    output reg  [12:0] n_pair,      // 等價對筆數（done 後有效）
    output reg         ovf,
    output reg  [42:0] st_data,     // {面積15, xmin7, xmax7, ymin7, ymax7}
    output reg  [25:0] pr_data,     // {小號13, 大號13}
    output reg         dbg_valid,   // 只給 tb_ccl 用，core 不接
    output reg  [12:0] dbg_label
);

    // TODO：照規格寫你的邏輯

endmodule
