// hist_stage.v —— H3 卡
// 規格：docs/specs/SPEC_H3_hist.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。


module hist_stage (
    input  wire        clk,       // 系統時脈
    input  wire        rst,       // 同步重置訊號，active high
    input  wire        clr,       // 開始清除 Histogram 的訊號
    output reg         clr_done,  // Histogram 清除完成訊號

    input  wire        in_valid,  // 目前輸入的灰階值是否有效
    input  wire [7:0]  in_g,      // 輸入 pixel 的灰階值 (0~255)

    output reg         done,      // Histogram 統計完成訊號
    output reg  [21:0] S_total,   // 所有 pixel 的灰階值總和

    input  wire [7:0]  rd_addr,    // H4 想要讀取的 Histogram 位址
    output wire [14:0] rd_data    // 該灰階值出現的次數
);

    // =====================================================
    // 1. Histogram RAM
    // =====================================================

    // 總共有 256 個 bins，分別對應灰階值 0~255。
    // mem[i] 代表灰階值 i 出現的次數。
    // 一張圖片共有 128 * 128 = 16384 個 pixels，
    // 因此需要 15 bits 才能儲存最大次數 16384。
    reg [14:0] mem [0:255];


    // =====================================================
    // 2. FSM 狀態定義
    // =====================================================

    localparam IDLE  = 2'd0;  // 等待 clr 訊號
    localparam CLEAR = 2'd1;  // 逐一將 Histogram RAM 清零
    localparam RUN   = 2'd2;  // 接收 pixel 並統計 Histogram

    reg [1:0] state;         // 記錄 FSM 目前所在的狀態


    // =====================================================
    // 3. 清除位址與 pixel 計數器
    // =====================================================

    // 記錄目前要清除的 RAM 位址，從 0 到 255。
    reg [7:0] clear_addr;

    // 記錄目前已經接收多少個有效的 pixels。
    // 最大值為 16384，因此需要 15 bits。
    reg [14:0] count;


    // =====================================================
    // 4. Pipeline 暫存器
    // =====================================================

    // 儲存從 RAM 讀取出來的 Histogram 舊值。
    reg [14:0] read_q;

    // 儲存上一個 clock 接收到的灰階值，
    // 讓下一個 clock 知道要寫回哪個 RAM 位址。
    reg [7:0] pipe_addr;

    // 表示 Pipeline 中是否有有效的資料需要處理。
    reg pipe_valid;

    // 表示 Pipeline 中的資料是否為最後一個 pixel。
    // 用來確保最後一筆資料寫回 RAM 後才發出 done。
    reg pipe_last;


    // =====================================================
    // 5. Forwarding 暫存器
    // =====================================================

    // 表示是否曾經有有效的 Histogram 寫回操作。
    reg last_valid;

    // 記錄上一次寫回 RAM 的位址。
    reg [7:0] last_addr;

    // 記錄上一次寫回 RAM 的最新 Histogram 數值。
    reg [14:0] last_value;

    // - Pipeline 暫存器記錄即將寫入的資料。
    // - Forwarding 暫存器記錄上一次已經寫入的資料。
    

    // =====================================================
    // 6. 判斷是否接收新的 pixel
    // =====================================================

    wire accept;

    // 必須同時滿足以下三個條件才接收輸入：
    // 1. FSM 處於 RUN 狀態
    // 2. in_valid 為 1，代表輸入資料有效
    // 3. 尚未接收完全部 16384 個 pixels
    assign accept = (state == RUN) &&
                    in_valid &&
                    (count < 15'd16384);


    // =====================================================
    // 7. Forwarding：處理連續相同灰階值的問題
    // =====================================================

    wire [14:0] old_value;  // 更新前的正確 Histogram 數值
    wire [14:0] new_value;  // 更新後的 Histogram 數值

    // 如果目前要更新的 RAM 位址與上一次寫入的位址相同，
    // 就直接使用上一次寫入的最新數值 last_value。
    // 否則，使用正常從 RAM 讀取的數值 read_q。
    // 這樣可以避免連續輸入相同灰階值時，
    // 因為 RAM 同時讀寫而讀到尚未更新的舊資料。
    assign old_value =
        (last_valid && pipe_addr == last_addr)
        ? last_value : read_q;

    // 每收到一個 pixel，就將對應的 Histogram bin 加 1。
    assign new_value = old_value + 15'd1;


    // =====================================================
    // 8. RAM 讀寫控制
    // =====================================================

    wire [7:0]  ram_rd_addr;  // RAM 讀取位址
    wire        ram_we;       // RAM write enable
    wire [7:0]  ram_wr_addr;  // RAM 寫入位址
    wire [14:0] ram_wr_data;  // RAM 寫入資料


    // 如果有新的有效 pixel，就讀取該灰階值對應的 bin；
    // 否則，讀取外部 H4 所指定的位址 rd_addr。
    assign ram_rd_addr = accept ? in_g : rd_addr;


    // 只有以下兩種情況允許寫入 RAM：
    // 1. CLEAR：需要將 RAM 中的數值清為 0
    // 2. RUN 且 pipe_valid 為 1：需要更新 Histogram
    //
    // 如果 rst 或 clr 為 1，則暫時禁止寫入 RAM。
    assign ram_we = !rst && !clr &&
                    ((state == CLEAR) ||
                    (state == RUN && pipe_valid));


    // CLEAR 狀態：寫入目前要清除的位址 clear_addr。
    // RUN 狀態：寫入 Pipeline 中儲存的位址 pipe_addr。
    assign ram_wr_addr = (state == CLEAR) ? clear_addr : pipe_addr;


    // CLEAR 狀態：將 Histogram bin 設為 0。
    // RUN 狀態：將計算完成的新數值寫回 RAM。
    assign ram_wr_data = (state == CLEAR) ? 15'd0 : new_value;


    // 同步讀取、同步寫入 RAM。
    // 所有讀寫操作都在 clk 的正緣進行。
    always @(posedge clk) begin

        // 讀取指定的 RAM 位址，並將結果儲存至 read_q。
        // 因此 RAM 的讀取需要一個 clock cycle。
        read_q <= mem[ram_rd_addr];

        // 只有 write enable 為 1 時才寫入 RAM。
        if (ram_we)
            mem[ram_wr_addr] <= ram_wr_data;

    end


    // 將 RAM 的讀取結果提供給下一個模組 H4。
    // H4 設定 rd_addr 後，需要經過 clock 正緣才能取得資料。
    assign rd_data = read_q;


    // =====================================================
    // 9. 主要控制電路
    // =====================================================
    always @(posedge clk) begin

        // -------------------------------------------------
        // Reset：重置所有控制暫存器
        // -------------------------------------------------

        if (rst) begin
            state       <= IDLE; // 回到初始狀態
            clr_done    <= 0;    // 清除完成訊號歸零
            done        <= 0;    // 統計完成訊號歸零
            S_total     <= 0;    // 灰階總和歸零
            clear_addr  <= 0;    // 清除位址歸零
            count       <= 0;    // pixel 計數器歸零

            // 清除 Pipeline 的資料與控制訊號。
            pipe_addr   <= 0;
            pipe_valid  <= 0;
            pipe_last   <= 0;

            // 清除 Forwarding 的相關資料。
            last_valid  <= 0;
            last_addr   <= 0;
            last_value  <= 0;

            // 注意：這裡沒有直接清除整個 Histogram RAM。
            // RAM 的清除會在 CLEAR 狀態中逐一進行。
        end


        // -------------------------------------------------
        // 收到 clr：準備開始處理新的一張圖片
        // -------------------------------------------------
        else if (clr) begin

            state       <= CLEAR; // 進入 CLEAR 狀態
            clr_done    <= 0;
            done        <= 0;
            S_total     <= 0;
            clear_addr  <= 0;     // 從 RAM 位址 0 開始清除
            count       <= 0;

            // 清除上一張圖片留下的 Pipeline 資料。
            pipe_addr   <= 0;
            pipe_valid  <= 0;
            pipe_last   <= 0;

            // 清除上一張圖片留下的 Forwarding 資料。
            last_valid  <= 0;
            last_addr   <= 0;
            last_value  <= 0;
        end


        // -------------------------------------------------
        // 正常運作
        // -------------------------------------------------
        else begin
            // 預設將完成訊號設為 0。
            // 只有在完成的那個 clock cycle 才設為 1，
            // 因此這兩個訊號都是 single-cycle pulse。
            clr_done <= 0;
            done     <= 0;

            case (state)
                // IDLE：等待開始
                IDLE: begin
                    // 目前不處理任何 pixel，
                    // 所以 Pipeline 中沒有有效資料。
                    pipe_valid <= 0;
                end

                // CLEAR：清除 Histogram RAM
                CLEAR: begin
                    
                    // RAM 寫入控制電路會在每個 clock
                    // 將 mem[clear_addr] 設為 0。

                    if (clear_addr == 8'd255) begin

                        // 位址 255 是最後一個 bin。
                        // 在此 clock 正緣完成最後一次清除。
                        clr_done <= 1;

                        // 清除完成，進入 RUN 狀態，
                        // 準備接收 pixel。
                        state <= RUN;
                    end
                    else begin
                        // 尚未清除完畢，移至下一個 RAM 位址。
                        clear_addr <= clear_addr + 1;
                    end
                end

                // RUN：接收 pixel 並更新 Histogram
                RUN: begin

                    // Pipeline Stage 1：接收 pixel、讀取 RAM

                    // 將目前是否接收有效資料的結果，
                    // 傳遞給下一個 clock 的 Pipeline Stage 2。
                    pipe_valid <= accept;

                    if (accept) begin

                        // 儲存目前 pixel 的灰階值，
                        // 下一個 clock 將使用此位址寫回 RAM。
                        pipe_addr <= in_g;

                        // 如果目前已接收 16383 個 pixels，
                        // 代表現在接收的是第 16384 個 pixel。
                        pipe_last <= (count == 15'd16383);

                        // 已接收的 pixel 數量加 1。
                        count <= count + 15'd1;

                        // 將目前的灰階值加入灰階總和。
                        // S_total = 所有有效 pixel 灰階值的總和。
                        S_total <= S_total + in_g;

                    end

                    // Pipeline Stage 2：Histogram 加 1、寫回

                    // pipe_valid 為 1，代表上一個 clock
                    // 有接收到有效 pixel，需要進行寫回。
                    if (pipe_valid) begin

                        // 此時 RAM 控制電路會將 new_value
                        // 寫回 mem[pipe_addr]。

                        // 記錄本次寫回的位址與最新數值，
                        // 供下一筆資料進行 Forwarding 使用。
                        last_valid <= 1;
                        last_addr  <= pipe_addr;
                        last_value <= new_value;

                        // 如果本次寫回的是最後一個 pixel，
                        // 代表全部 Histogram 統計已經完成。
                        if (pipe_last)
                            done <= 1;

                    end

                end

                // Default：避免 FSM 停留在未定義的狀態
                default: begin
                    state      <= IDLE;
                    pipe_valid <= 0;
                end
            endcase
        end
    end
endmodule
