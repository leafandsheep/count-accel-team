// gray_stage.v —— H1 卡
// 規格：docs/specs/SPEC_H1_gray.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module gray_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        in_valid,
    input  wire [31:0] in_rgb,
    output reg         out_valid,
    output reg  [7:0]  out_g
);

    // TODO：照規格寫你的邏輯
    // 暫存輸入的 RGB 像素與有效訊號
    reg [23:0] rgb_reg;
    reg        valid_reg;

    // RGB 三個顏色通道，各占 8 bits
    wire [7:0] r;
    wire [7:0] g;
    wire [7:0] b;

    // 暫存灰階轉換的加權運算結果
    wire [15:0] sum;

    // 從 24-bit RGB 資料中取出各顏色通道
    assign r = rgb_reg[23:16];  // Red
    assign g = rgb_reg[15:8];   // Green
    assign b = rgb_reg[7:0];    // Blue

    // 灰階轉換公式：
    // Gray = (77 * R + 150 * G + 29 * B) / 256
    // 此處先計算分子，避免使用浮點數運算
    assign sum = r * 16'd77
               + g * 16'd150
               + b * 16'd29;

    // 在每次 clock 的上升緣執行
    always @(posedge clk) begin
        if (rst) begin
            // Reset 時，將所有暫存器與輸出歸零
            rgb_reg   <= 24'd0;
            valid_reg <= 1'b0;
            out_valid <= 1'b0;
            out_g     <= 8'd0;
        end
        else begin
            // Pipeline Stage 1：暫存輸入資料
            rgb_reg   <= in_rgb[23:0];
            valid_reg <= in_valid;

            // Pipeline Stage 2：輸出灰階結果
            // 將有效訊號同步傳遞至輸出端
            out_valid <= valid_reg;

            // 取 sum 的高 8 bits，相當於右移 8 bits
            // 也就是除以 256 並捨去小數部分
            out_g     <= sum[15:8];
        end
    end
endmodule
