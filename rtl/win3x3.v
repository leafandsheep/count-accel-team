// win3x3.v —— H2 卡
// 規格：docs/specs/SPEC_H2_win3x3_gauss.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

// 將原本一個一個進來的灰階 pixel，組合成一個 3×3 的視窗，讓後面的 gauss_stage 可以直接使用這 9 個 pixel 進行高斯濾波 // 

module win3x3 (
    input  wire        clk,         // 時脈訊號
    input  wire        rst,         // 重置信號
    input  wire        start,       // 開始處理一張新的影像
    input  wire        in_valid,    // 表示目前輸入的像素有效
    input  wire [7:0]  in_g,        // 輸入的 8-bit 灰階像素
    output reg         out_valid,   // 表示目前輸出的視窗有效
    output reg  [71:0] out_win,     // 3×3 視窗，共 9 個 8-bit 像素 (9*8=72)
    output reg         out_border  // 表示視窗中心是否為邊界像素
);

    // Shift Register（移位暫存器）
    // 儲存前面已經輸入的 258 個像素
    // s[0]   是上一個輸入的像素
    // s[257] 是目前儲存最久的像素
    reg [7:0] s [0:257];  // 宣告 258 個 8-bit 暫存器

    // 記錄目前已經接收多少個有效像素
    // 15 bits 可以表示 0 ~ 32767
    reg [14:0] count;

    // for 迴圈使用的變數
    integer i;

    // 目前 3×3 視窗中心的像素編號
    // 因為當右下角像素輸入時，中心像素位於前面 129 個位置
    // 129 = 128（一整列）+ 1（一個像素）
    wire [14:0] p = count - 15'd129;

    // 將一維像素編號 p 轉換成二維座標
    // 影像寬度為 128，也就是 2^7
    wire [6:0] px = p[6:0];   // x 座標，相當於 p % 128
    wire [6:0] py = p[13:7];  // y 座標，相當於 p / 128


    // 每次 clk 的上升緣執行
    always @(posedge clk) begin

        // 重置或開始處理新的影像
        if (rst || start) begin  // 同步 reset

            count <= 0;       // 重新開始計算像素數量
            out_valid <= 0;   // 目前沒有有效輸出
            out_win <= 0;     // 清除輸出的 3×3 視窗
            out_border <= 0;  // 清除邊界標記

        end

        else begin

            // 預設沒有有效輸出
            // 只有成功產生視窗時，才會設成 1
            out_valid <= 0;

            // 只有輸入像素有效，而且尚未接收完所有資料時
            // 才進行像素儲存及視窗產生
            
            // 16513 = 16384 + 129
            // 16384 是 128×128 的影像像素總數
            // 額外的 129 筆資料用來推進最後尚未輸出的視窗
            if (in_valid && count < 15'd16513) begin

                // === shift register === //
                // 將目前輸入的像素放入暫存器的第一個位置
                s[0] <= in_g;

                // 將原本儲存的所有像素往後移動一格
                // 使用非阻塞賦值 <=，因此每個位置取得的
                // 都是這次 clk 上升緣之前的舊資料
                for (i = 1; i < 258; i = i + 1) begin
                    s[i] <= s[i-1];
                end

                // 當 count = 129 時，第一個視窗中心為 p = 0
                // 因此從這時候開始輸出視窗
                // 邊界視窗中的部分資料可能無效，
                // 由 out_border 標記並交給後續模組處理
                if (count >= 15'd129) begin

                    // 告訴下一個模組目前有有效的視窗輸出
                    out_valid <= 1;

                    // 將 9 個像素組合成一個 72-bit 的輸出
                    // 每一列包含 3 個像素，總共有 3 列
                    
                    // s[257]  s[256]  s[255]  上排
                    // s[129]  s[128]  s[127]  中排
                    // s[1]    s[0]    in_g    下排
                    
                    // s[128] 為視窗中心像素
                    // in_g   為目前輸入的像素（右下角）
                    out_win <= {
                        s[257], s[256], s[255],
                        s[129], s[128], s[127],
                        s[1],   s[0],   in_g
                    };  // 串接運算

                    // 判斷中心像素是否位於影像的四周邊界
                    // px == 0   ：最左邊
                    // px == 127 ：最右邊
                    // py == 0   ：最上面
                    // py == 127 ：最下面
                    //
                    // 只要符合其中一個條件，out_border 就為 1
                    out_border <=
                        (px == 0) || (px == 127) ||
                        (py == 0) || (py == 127);

                end

                // 成功接收一個有效像素，計數器加 1
                count <= count + 1'b1;

            end

        end

    end

endmodule
