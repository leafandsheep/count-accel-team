// gauss_stage.v —— H2 卡
// 規格：docs/specs/SPEC_H2_win3x3_gauss.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

// 主要任務
// 1. 在裡面放入一個 win3x3 模組。
// 2. 將取得的 9 個像素做高斯加權平均。

module gauss_stage (
    input  wire        clk,        // 時脈訊號
    input  wire        rst,        // 重置信號
    input  wire        start,      // 開始處理新的一張影像
    input  wire        in_valid,   // 輸入像素是否有效
    input  wire [7:0]  in_g,       // 輸入的 8-bit 灰階像素
    output reg         out_valid,  // 輸出像素是否有效
    output reg  [7:0]  out_g       // 經過 Gaussian Blur 的灰階像素
);

    // 宣告連接子模組的 wire
    // win3x3 模組的輸出訊號
    wire        win_valid;        // 3×3 window 是否有效
    wire [71:0] win;              // 9 個像素，每個像素 8-bit
    wire        border;           // 中心像素是否位於影像邊界

    // 呼叫 win3x3 模組，取得 3×3 的像素視窗
    win3x3 u_win (
        .clk(clk),
        .rst(rst),
        .start(start),
        .in_valid(in_valid),
        .in_g(in_g),
        .out_valid(win_valid),
        .out_win(win),
        .out_border(border)
    );

    // 將 72-bit window 拆成 9 個像素
    
    // 像素排列方式：
    // a  b  c
    // d  e  f
    // g  h  i
    
    // 每個像素原本為 8-bit，前面補上 4 個 0，
    // 擴充成 12-bit，避免後續加權運算發生溢位
    wire [11:0] a = {4'b0, win[71:64]};
    wire [11:0] b = {4'b0, win[63:56]};
    wire [11:0] c = {4'b0, win[55:48]};
    wire [11:0] d = {4'b0, win[47:40]};
    wire [11:0] e = {4'b0, win[39:32]};  // 中心像素
    wire [11:0] f = {4'b0, win[31:24]};
    wire [11:0] g = {4'b0, win[23:16]};
    wire [11:0] h = {4'b0, win[15:8]};
    wire [11:0] i = {4'b0, win[7:0]};

    // 儲存 Gaussian 加權後的總和
    // 最大值為 255 × 16 = 4080，因此需要 12-bit
    wire [11:0] sum;

    // Gaussian Kernel：
    // 1  2  1
    // 2  4  2
    // 1  2  1
    
    // 左移 1 bit 相當於乘以 2
    // 左移 2 bits 相當於乘以 4
    // 此處先計算加權總和，尚未除以 16
    assign sum = a + (b << 1) + c
               + (d << 1) + (e << 2) + (f << 1)
               + g + (h << 1) + i;

    // 在每次 clk 的上升緣更新輸出
    always @(posedge clk) begin

        // 重置或開始處理新影像時，清空輸出
        if (rst || start) begin
            out_valid <= 0;
            out_g <= 0;
        end

        else begin

            // 將 window 的 valid 訊號傳遞至輸出
            out_valid <= win_valid;

            // 只有在 window 有效時才更新輸出像素
            if (win_valid) begin

                // 如果中心像素位於影像邊界，
                // 不進行 Gaussian Blur，直接輸出原始中心像素
                if (border)
                    out_g <= win[39:32];

                // 如果不是邊界，則輸出 Gaussian Blur 的結果
                // 取 sum[11:4] 相當於將 sum 右移 4 bits，
                // 也就是除以 16，捨去小數部分 (加權相加等於16，所以要除回來)
                else
                    out_g <= sum[11:4];

            end

        end

    end

endmodule
