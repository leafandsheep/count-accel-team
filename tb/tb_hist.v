`timescale 1ns/1ps

/*
 * ============================================================
 * H3 - Histogram Stage Testbench
 * ============================================================
 *
 * 【測試目的】
 *
 * 驗證 hist_stage 是否能正確接收一張 128 × 128 的灰階影像，
 * 統計每種亮度值（0~255）出現的次數，並計算所有亮度的總和。
 *
 * Histogram：h[v] = 亮度 v 出現的次數
 * S_total  ：所有 16384 筆 pixel 的亮度總和
 *
 *
 * 【主要執行流程】
 *
 * 1. 讀取 Golden Model 產生的輸入資料與標準答案。
 * 2. 產生自行設計的對抗測試序列。
 * 3. Reset hist_stage。
 * 4. 依序執行三趟測試，每趟都包含：
 *
 *      發出 clr
 *          ↓
 *      等待 clr_done
 *          ↓
 *      輸入 16384 筆 pixel
 *          ↓
 *      等待 done
 *          ↓
 *      逐一讀取 256 格 Histogram
 *          ↓
 *      比對 Histogram 與 S_total
 *          ↓
 *      檢查完成訊號的次數與時序
 *
 * 5. 統計所有錯誤，最後輸出 PASS 或 FAIL。
 *
 *
 * 【三趟測試內容】
 *
 * Round 1：輸入 Golden Model 提供的影像。
 *          測試 Histogram 與 S_total 的基本功能。
 *
 * Round 2：輸入自行產生的對抗序列。
 *          測試連續相同亮度造成的讀寫衝突，
 *          確認 forwarding 是否正確運作。
 *          收滿 16384 筆後，額外輸入 300 筆資料，
 *          確認 hist_stage 是否會忽略多餘的輸入。
 *
 * Round 3：再次輸入第一趟的影像。
 *          測試 clr 是否真的清除上一趟留下的資料。
 *
 *
 * 【其他測試項目】
 *
 * 1. GAPS 模式：隨機插入空拍，測試不連續的輸入。
 * 2. 同步讀取：確認 Histogram 的讀取時序正確。
 * 3. done：確認每趟只出現一次，且不會過早發出。
 * 4. clr_done：確認每趟只出現一次。
 * 5. 讀檔檢查：避免測試資料不存在時產生假 PASS。
 * 6. Timeout：避免等待完成訊號時永遠卡住。
 *
 * ============================================================
 */

module tb_hist;

    // ========================================================
    // 1. Clock Generation
    // ========================================================

    // Clock 初始值為 0
    reg clk = 0;

    // 每隔 5 ns 反轉一次 Clock
    // 完整週期為 10 ns，頻率為 100 MHz
    always #5 clk = ~clk;


    // ========================================================
    // 2. DUT 的輸入與輸出訊號
    // ========================================================

    // 同步、高態 Reset
    reg        rst;

    // 清除 Histogram 的控制訊號
    reg        clr;

    // Histogram 清除完成訊號
    wire       clr_done;

    // 代表目前輸入的 pixel 是否有效
    reg        in_valid;

    // 輸入的灰階亮度，範圍為 0~255
    reg [7:0]  in_g;

    // 16384 筆 pixel 全部處理完成的訊號
    wire       done;

    // 所有 pixel 的亮度總和
    // 最大值為 16384 × 255 = 4177920，因此需要 22 bits
    wire [21:0] S_total;

    // Histogram 的讀取位址，範圍為 0~255
    reg  [7:0] rd_addr;

    // 讀取指定亮度的出現次數
    // 最大值為 16384，因此需要 15 bits
    wire [14:0] rd_data;


    // ========================================================
    // 3. 儲存 Golden Model 的測試資料與標準答案
    // ========================================================

    // 儲存 16384 筆輸入 pixel
    // 每個 pixel 為 8 bits
    reg [7:0]  img_in [0:16383];

    // 儲存 Golden Histogram 的 256 格標準答案
    // 使用 16 bits 配合 hex 檔案的格式
    reg [15:0] img_h  [0:255];

    // 儲存 Golden S_total 的標準答案
    // 使用 24 bits 配合 hex 檔案的格式
    // 因為 $readmemh 需要讀入記憶體陣列，所以宣告成 [0:0]
    reg [23:0] img_S  [0:0];


    // ========================================================
    // 4. 對抗測試序列與期望結果
    // ========================================================

    // 第二趟測試使用的 16384 筆對抗序列
    reg [7:0] seq [0:16383];

    // 由 testbench 自行計算或從答案檔讀入的 Histogram
    integer exp_h [0:255];

    // 期望的亮度總和
    integer exp_S;


    // ========================================================
    // 5. 測試模式與隨機參數
    // ========================================================

    // 儲存測試圖名，例如 coins、black、edge
    string img;

    // GAPS 模式下，在最後的測試結果加上 " (GAPS)"
    string suffix;

    // gaps = 0：每拍連續輸入資料
    // gaps = 1：隨機插入空拍
    integer gaps;

    // 對抗序列使用的亂數種子
    integer seed = 12345;

    // GAPS 模式使用的亂數種子
    // 使用固定且獨立的 seed，讓測試結果可以重現
    integer gap_seed = 54321;


    // ========================================================
    // 6. 錯誤紀錄與迴圈變數
    // ========================================================

    // 累計三趟測試的錯誤總數
    integer errors = 0;

    // 紀錄是否發生讀檔錯誤
    // 0：正常，1：讀檔失敗或資料不完整
    integer read_error = 0;

    // for 迴圈使用的變數
    integer i;


    // ========================================================
    // 7. 紀錄完成訊號的出現次數
    // ========================================================

    // done 從模擬開始到目前為止出現的總次數
    integer done_count = 0;

    // clr_done 從模擬開始到目前為止出現的總次數
    integer clr_count  = 0;


    // ========================================================
    // 8. 紀錄 Clock Cycle
    // ========================================================

    // 目前經過的 Clock Cycle 數量
    integer cycle = 0;

    // 最近一次 done 出現時的 Cycle
    integer done_cycle = 0;

    // 最近一次 clr_done 出現時的 Cycle
    integer clr_cycle  = 0;


    // ========================================================
    // 9. Instantiate DUT
    // ========================================================

    // DUT = Device Under Test
    // 將要測試的 hist_stage 模組放入 testbench，
    // 並將 testbench 的各個訊號接到 DUT 的對應 port
    hist_stage dut (
        .clk(clk),
        .rst(rst),
        .clr(clr),
        .clr_done(clr_done),
        .in_valid(in_valid),
        .in_g(in_g),
        .done(done),
        .S_total(S_total),
        .rd_addr(rd_addr),
        .rd_data(rd_data)
    );


    // ========================================================
    // 10. Clock Cycle Counter
    // ========================================================

    // 每次 Clock 上升緣，cycle 就加 1
    // 用來計算清除 Histogram 與處理完成的延遲
    always @(posedge clk)
        cycle = cycle + 1;


    // ========================================================
    // 11. 監控 done 與 clr_done
    // ========================================================

    // 選擇在 Clock 下降緣檢查，
    // 因為 DUT 通常會在 Clock 上升緣更新暫存器。
    // 等到下降緣再讀取，可以避開同時更新造成的競爭問題。
    always @(negedge clk) begin

        // Reset 期間不紀錄完成訊號
        if (!rst) begin

            // 如果 done 為 1，代表觀察到一次完成訊號
            if (done === 1'b1) begin

                // 累計 done 出現的次數
                done_count = done_count + 1;

                // 紀錄 done 出現在哪個 Clock Cycle
                done_cycle = cycle;
            end

            // 如果 clr_done 為 1，代表觀察到一次清除完成訊號
            if (clr_done === 1'b1) begin

                // 累計 clr_done 出現的次數
                clr_count = clr_count + 1;

                // 紀錄 clr_done 出現的 Clock Cycle
                clr_cycle = cycle;
            end
        end
    end


    // ========================================================
    // 12. Task：tick
    // ========================================================

    // tick 的功能是等待下一個 Clock 上升緣，
    // 並額外等待 1 ns，讓 DUT 的暫存器完成更新。
    //
    // 之後只需要呼叫 tick，就不用一直重複撰寫
    // @(posedge clk);
    // #1;

    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask


    // ========================================================
    // 13. Task：run_pass
    // ========================================================

    // 執行一趟完整的 Histogram 測試。
    //
    // round_no = 1：Golden 影像測試
    // round_no = 2：對抗序列測試 + 多餘輸入測試
    // round_no = 3：再次輸入 Golden 影像，驗證 clr
    //
    // 使用 task 可以避免三趟測試重複撰寫相同的程式碼。

    task run_pass;

        // 目前執行的是第幾趟測試
        input integer round_no;

        // Task 內部使用的迴圈變數
        integer k;

        // 這一趟開始前 done 已經出現的次數
        integer base_done;

        // 這一趟開始前 clr_done 已經出現的次數
        integer base_clr;

        // 發出 clr 的 Clock Cycle
        integer start_cycle;

        // 最後一筆正常 pixel 被送入的 Clock Cycle
        integer last_cycle;

        // 這一趟開始前累計的錯誤數
        integer old_errors;

        begin

            // 記住之前的錯誤數，
            // 最後相減就可以得到這一趟新增的錯誤數
            old_errors = errors;

            // 記住目前完成訊號的累計次數，
            // 因為 done_count 和 clr_count 不會每趟重新歸零
            base_done = done_count;
            base_clr  = clr_count;


            // ------------------------------------------------
            // Step 1：準備期望的 Histogram 與 S_total
            // ------------------------------------------------

            // 第二趟使用自行產生的對抗序列，
            // 因此不能直接使用影像的 Golden 答案，
            // 必須由 testbench 自己計算正確答案。
            if (round_no == 2) begin

                // 將期望的亮度總和歸零
                exp_S = 0;

                // 將期望的 256 格 Histogram 全部歸零
                for (k = 0; k < 256; k = k + 1)
                    exp_h[k] = 0;

                // 逐一處理全部 16384 筆對抗序列
                for (k = 0; k < 16384; k = k + 1) begin

                    // 以 pixel 的亮度值作為 Histogram index，
                    // 將該亮度的出現次數加 1
                    exp_h[seq[k]] = exp_h[seq[k]] + 1;

                    // 將目前 pixel 的亮度加入總和
                    exp_S = exp_S + seq[k];
                end
            end

            // 第一趟與第三趟使用 Golden 影像，
            // 因此直接使用答案檔中的標準答案。
            else begin

                // 取得 Golden S_total
                exp_S = img_S[0];

                // 將 Golden Histogram 複製到 exp_h
                for (k = 0; k < 256; k = k + 1)
                    exp_h[k] = img_h[k];
            end


            // ------------------------------------------------
            // Step 2：清除 Histogram
            // ------------------------------------------------

            // 清除期間不輸入任何有效資料
            in_valid = 0;

            // 啟動 DUT 的清除功能
            clr = 1;

            // 等待一個 Clock，讓 DUT 接收到 clr
            tick;

            // 紀錄 DUT 接收到 clr 的 Cycle
            start_cycle = cycle;

            // clr 只需要維持一拍
            clr = 0;

            // 等待 clr_count 改變，
            // 代表 DUT 已經發出 clr_done
            while (clr_count == base_clr)
                tick;


            // ------------------------------------------------
            // Step 3：輸入 16384 筆 pixel
            // ------------------------------------------------

            for (k = 0; k < 16384; k = k + 1) begin

                // 如果開啟 GAPS 模式，就隨機插入空拍。
                //
                // $random(gap_seed) & 3：
                // 取亂數最低的 2 bits，結果為 0~3。
                //
                // 當結果等於 0 時，代表插入一個空拍，
                // 因此約有 25% 的機率插入空拍。
                //
                // 使用 while 而不是 if，
                // 代表可能連續插入多個空拍。
                while (gaps &&
                       (($random(gap_seed) & 3) == 0)) begin

                    // 這一拍沒有有效的 pixel
                    in_valid = 0;

                    // 等待一個 Clock
                    tick;
                end

                // 準備輸入一筆有效的 pixel
                in_valid = 1;

                // 第二趟輸入對抗序列
                if (round_no == 2)
                    in_g = seq[k];

                // 第一趟與第三趟輸入 Golden 影像
                else
                    in_g = img_in[k];

                // 等待 Clock 上升緣，
                // 讓 DUT 接收目前這筆 pixel
                tick;
            end

            // 紀錄第 16384 筆 pixel 被送入的 Cycle
            // 之後用來計算 done 的延遲
            last_cycle = cycle;


            // ------------------------------------------------
            // Step 4：測試多餘輸入是否被忽略
            // ------------------------------------------------

            // 規格要求只處理前 16384 筆有效資料。
            // 第 16385 筆開始的資料都必須忽略。
            //
            // 因此第二趟測試在送完正常資料後，
            // 不停頓地額外送入 300 筆亮度為 1 的 pixel。
            //
            // 正確情況：
            // exp_h[1] 對應的 Histogram 結果不會多出 300，
            // S_total 也不會多加 300，
            // done 不會再次出現。

            if (round_no == 2) begin

                for (k = 0; k < 300; k = k + 1) begin

                    // 持續送出有效資料
                    in_valid = 1;

                    // 額外的 pixel 亮度固定為 1
                    in_g = 8'd1;

                    tick;
                end
            end

            // 所有輸入資料皆已送完
            in_valid = 0;


            // ------------------------------------------------
            // Step 5：等待 done
            // ------------------------------------------------

            // 使用 done_count 判斷是否完成，
            // 而不是直接使用 while (!done)。
            //
            // 原因：
            // done 是只有一拍的脈衝。
            // 第二趟在輸入額外 300 筆資料的期間，
            // done 可能早就出現過並回到 0。
            //
            // 使用 done_count 就可以知道 done 是否曾出現，
            // 避免錯過 done 而一直等待。

            while (done_count == base_done)
                tick;

            // 額外等待 5 個 Clock，
            // 觀察 DUT 是否又發出不必要的 done，
            // 並讓輸出狀態穩定。
            repeat (5)
                tick;


            // ------------------------------------------------
            // Step 6：逐一讀取並比對 256 格 Histogram
            // ------------------------------------------------

            for (k = 0; k < 256; k = k + 1) begin

                // 指定要讀取的 Histogram 位址
                rd_addr = k;

                // Histogram 採用同步讀取，
                // 因此必須等一個 Clock 才能取得對應資料
                tick;

                // 比較 DUT 的輸出與期望結果。
                //
                // rd_data 為 15 bits，
                // 因此取 exp_h[k] 的最低 15 bits 進行比較。
                //
                // 使用 !== 而不是 !=，
                // 可以確保遇到 X 或 Z 時也被判定為不符。
                if (rd_data !== exp_h[k][14:0]) begin

                    // 為避免錯誤太多造成畫面被洗版，
                    // 每趟最多顯示前 5 筆 Histogram 錯誤
                    if ((errors - old_errors) < 5)
                        $display(
                            "Round %0d h[%0d]: exp=%0d got=%0d",
                            round_no, k,
                            exp_h[k], rd_data
                        );

                    // 即使不顯示，仍然累計所有錯誤
                    errors = errors + 1;
                end
            end


            // ------------------------------------------------
            // Step 7：比對亮度總和 S_total
            // ------------------------------------------------

            // S_total 為 22 bits，
            // 因此取 exp_S 的最低 22 bits 進行比較。
            if (S_total !== exp_S[21:0]) begin

                // 顯示期望值與 DUT 的實際輸出
                $display(
                    "Round %0d S_total: exp=%0d got=%0d",
                    round_no, exp_S, S_total
                );

                // 累計錯誤數
                errors = errors + 1;
            end


            // ------------------------------------------------
            // Step 8：檢查 done 與 clr_done 的次數及時序
            // ------------------------------------------------

            // 目前的 done_count 減去這趟開始前的次數，
            // 就可以得到這一趟 done 出現的次數。
            //
            // 正確情況下，每趟只能出現一次 done。
            // 如果沒有出現 done，前面的 while 最終會 timeout；
            // 如果出現多次，則會在此處被判定為錯誤。

            if ((done_count - base_done) !== 1) begin

                $display("Round %0d: wrong done count",
                         round_no);

                errors = errors + 1;
            end

            // 同樣地，每趟只能出現一次 clr_done
            if ((clr_count - base_clr) !== 1) begin

                $display("Round %0d: wrong clr_done count",
                         round_no);

                errors = errors + 1;
            end

            // done 不應在最後一筆 pixel 送入時，
            // 或者最後一筆 pixel 送入之前出現。
            //
            // 因為最後一筆 pixel 還需要經過讀取、
            // 計算及寫回 Histogram 的管線處理。
            if (done_cycle <= last_cycle) begin

                $display("Round %0d: done too early",
                         round_no);

                errors = errors + 1;
            end


            // ------------------------------------------------
            // Step 9：顯示這一趟的測試結果
            // ------------------------------------------------

            // clear cycles：
            // clr_done 出現的 Cycle 減去 clr 發出的 Cycle。
            //
            // done delay：
            // done 出現的 Cycle 減去最後一筆輸入的 Cycle。
            //
            // errors：
            // 目前錯誤總數減去這一趟開始前的錯誤數。

            $display(
                "Round %0d: clear=%0d cycles, done delay=%0d, errors=%0d",
                round_no,
                clr_cycle - start_cycle,
                done_cycle - last_cycle,
                errors - old_errors
            );

        end
    endtask


    // ========================================================
    // 14. Main Testbench
    // ========================================================

    // initial block 會在模擬開始時執行一次
    // 這個區塊負責整個 testbench 的主要測試流程。

    initial begin


        // ----------------------------------------------------
        // Step 1：取得測試參數 IMG 與 GAPS
        // ----------------------------------------------------

        // 從執行模擬時的指令取得圖名。
        //
        // 例如：
        // vvp -n build/tb_hist +IMG=black
        //
        // 如果沒有提供 IMG，就預設使用 coins。
        if (!$value$plusargs("IMG=%s", img))
            img = "coins";

        // 取得是否開啟 GAPS 模式。
        //
        // +GAPS=1：隨機插入空拍
        // +GAPS=0：連續輸入資料
        //
        // 如果沒有提供 GAPS，就預設為 0。
        if (!$value$plusargs("GAPS=%d", gaps))
            gaps = 0;

        // 如果開啟 GAPS 模式，
        // 最後輸出的測試結果會加上 " (GAPS)"。
        if (gaps)
            suffix = " (GAPS)";
        else
            suffix = "";


        // ----------------------------------------------------
        // Step 2：初始化所有輸入訊號
        // ----------------------------------------------------

        // 啟動時先保持 Reset
        rst      = 1;

        // 尚未要求清除 Histogram
        clr      = 0;

        // 尚未輸入有效資料
        in_valid = 0;

        // 輸入亮度初始值
        in_g     = 0;

        // 讀取位址初始值
        rd_addr  = 0;


        // ----------------------------------------------------
        // Step 3：讀取 Golden Model 測試資料
        // ----------------------------------------------------

        // $readmemh 可以將十六進位的文字檔讀入陣列。
        //
        // 使用字串串接的方式組成檔案路徑，
        // 例如 img = "coins" 時，路徑就是：
        // tb/data/coins/hist_in.hex

        // 讀取 16384 筆輸入 pixel
        $readmemh(
            {"tb/data/", img, "/hist_in.hex"},
            img_in
        );

        // 讀取 256 格 Histogram 的標準答案
        $readmemh(
            {"tb/data/", img, "/hist_out.hex"},
            img_h
        );

        // 讀取 S_total 的標準答案
        $readmemh(
            {"tb/data/", img, "/hist_out_S.hex"},
            img_S
        );


        // ----------------------------------------------------
        // Step 4：確認測試資料是否成功讀取
        // ----------------------------------------------------

        // 如果檔案不存在或資料不完整，
        // 尚未被寫入的陣列元素可能會是 X。
        //
        // ^ 是 reduction XOR，
        // 會將一個變數的所有 bits 進行 XOR 運算。
        //
        // 只要其中有任何一個 bit 為 X 或 Z，
        // reduction XOR 的結果就會是 X。
        //
        // 因此可以使用 (^data) === 1'bx
        // 判斷資料是否含有未知值。

        // 檢查 S_total 的答案是否成功讀取
        if ((^img_S[0]) === 1'bx)
            read_error = 1;

        // 檢查所有 256 格 Histogram 的答案
        for (i = 0; i < 256; i = i + 1)
            if ((^img_h[i]) === 1'bx)
                read_error = 1;

        // 檢查全部 16384 筆輸入 pixel
        for (i = 0; i < 16384; i = i + 1)
            if ((^img_in[i]) === 1'bx)
                read_error = 1;

        // 如果任何一個檔案讀取失敗，
        // 直接輸出 FAIL 並結束模擬。
        //
        // 避免在沒有正確測試資料的情況下繼續執行，
        // 導致不可靠的測試結果。

        if (read_error) begin

            $display("答案檔沒讀到或資料不完整");

            $display("FAIL tb_hist %s%s (read error)",
                     img, suffix);

            $finish;
        end


        // ----------------------------------------------------
        // Step 5：產生第二趟測試使用的對抗序列
        // ----------------------------------------------------

        // 產生各種容易造成 Histogram 讀寫衝突的輸入，
        // 用來驗證 forwarding 是否能正確處理不同情況。

        for (i = 0; i < 16384; i = i + 1) begin

            // Case 1：第 0~2999 筆
            // 連續 3000 筆相同亮度 200
            //
            // 200, 200, 200, 200, ...
            //
            // 測試連續相同位址的讀寫衝突，
            // 如果沒有 forwarding，很容易發生計數錯誤。
            if (i < 3000)
                seq[i] = 200;


            // Case 2：第 3000~5999 筆
            // 亮度 11 與 10 交替出現
            //
            // 11, 10, 11, 10, ...
            //
            // 測試相隔兩筆出現相同亮度的情況。
            else if (i < 6000)
                seq[i] = (i % 2 == 0) ? 11 : 10;


            // Case 3：第 6000~8999 筆
            // 亮度 5、6、7 循環出現
            //
            // 5, 6, 7, 5, 6, 7, ...
            //
            // 測試相隔三筆出現相同亮度的情況。
            else if (i < 9000)
                seq[i] = 5 + (i % 3);


            // Case 4：第 9000~10999 筆
            // 每兩筆切換一次亮度
            //
            // 0, 0, 255, 255, 0, 0, 255, 255, ...
            //
            // 測試短時間內的連續相同亮度，
            // 同時測試最小亮度 0 與最大亮度 255。
            else if (i < 11000)
                seq[i] = (i % 4 < 2) ? 0 : 255;


            // Case 5：第 11000~12999 筆
            // 三筆 77 接著一筆 99，重複循環
            //
            // 77, 77, 77, 99, ...
            //
            // 測試連續三筆相同亮度後切換位址的情況。
            else if (i < 13000)
                seq[i] = (i % 4 == 3) ? 99 : 77;


            // Case 6：第 13000~16383 筆
            // 隨機產生 0~7 的亮度
            //
            // 8'h07 = 00000111
            // 透過 AND 運算保留亂數最低的 3 bits，
            // 因此結果一定落在 0~7。
            //
            // 因為只有 8 種可能的亮度，
            // 可以增加隨機發生讀寫衝突的機率。
            else
                seq[i] = $random(seed) & 8'h07;
        end


        // ----------------------------------------------------
        // Step 6：執行 Reset
        // ----------------------------------------------------

        // 讓 rst 維持高態兩個 Clock，
        // 確保 DUT 的控制暫存器完成初始化。
        repeat (2)
            tick;

        // 解除 Reset，準備開始正式測試
        rst = 0;


        // ----------------------------------------------------
        // Step 7：依序執行三趟測試
        // ----------------------------------------------------

        // 第一趟：Golden 影像，驗證基本功能
        run_pass(1);

        // 第二趟：對抗序列，驗證 forwarding，
        // 並檢查超過 16384 筆的輸入是否被忽略
        run_pass(2);

        // 第三趟：再次輸入 Golden 影像，
        // 驗證 clr 是否真的清除前一趟的資料
        //
        // 注意：三趟之間不會重新 Reset，
        // 而是依靠每一趟開始時的 clr 清除資料。
        run_pass(3);


        // ----------------------------------------------------
        // Step 8：輸出最終測試結果
        // ----------------------------------------------------

        // 如果三趟測試都沒有發生任何錯誤，
        // 則輸出 PASS。
        if (errors == 0)

            $display("PASS tb_hist %s%s",
                     img, suffix);

        // 只要有任何一項測試出錯，
        // 就輸出 FAIL 並顯示累計的錯誤總數。
        else

            $display("FAIL tb_hist %s%s (%0d mismatches)",
                     img, suffix, errors);

        // 結束模擬
        $finish;

    end


    // ========================================================
    // 15. Timeout Protection
    // ========================================================

    // 這個 initial block 與主要測試流程同時執行。
    //
    // 如果 DUT 發生錯誤，導致 clr_done 或 done 永遠不出現，
    // run_pass 內的 while 迴圈就可能永遠卡住。
    //
    // 因此設定最長模擬時間為 50,000,000 ns，也就是 50 ms。
    // 超過時間仍未結束，就直接輸出 FAIL。

    initial begin

        #50_000_000;

        $display("FAIL tb_hist %s%s (timeout)",
                 img, suffix);

        $finish;
    end

endmodule
