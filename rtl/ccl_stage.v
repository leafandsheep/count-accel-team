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

    reg v1;
    reg [12:0] lb [127:0];
    reg [12:0] up_left_r;
    reg [12:0] up_r;
    reg [12:0] up_right_r;//lb讀出要傳進來這裡
    reg [12:0] left_r;
    wire[6:0] addr_lb = in_x+1;//一個給出lb讀哪格的加法器
    reg [6:0]x1;
    reg [6:0]y1;//放回lb 檢查邊界要用
    reg b1;
    reg [12:0]label_cnt; //記到第幾個號


    wire [12:0] am_ul =  (x1==0||y1==0) ? 0 : up_left_r; //am_ul 是aftermask的左上
    wire [12:0] am_u =  (y1==0) ? 0 : up_r;
    wire [12:0] am_ur =  (x1==127||y1==0) ? 0 : up_right_r;
    wire [12:0] am_l =  (x1==0) ? 0 :left_r;

    //接著把四格中為零的拉13個1
    wire [12:0] la_ul =  (am_ul ==0) ? 13'h1FFF : am_ul; //am_ul 是aftermask的左上
    wire [12:0] la_u =  (am_u==0) ? 13'h1FFF : am_u;
    wire [12:0] la_ur =  (am_ur==0) ? 13'h1FFF : am_ur;
    wire [12:0] la_l =  (am_l==0) ? 13'h1FFF :am_l ;

    wire [12:0] m1 = (la_ul<la_u)? la_ul:la_u;
    wire [12:0] m2 = (la_ur<la_l)? la_ur:la_l;
    wire [12:0] m3 = (m1<m2)? m1:m2;

    wire is_new = (b1 ==1&& m3 == 13'h1FFF)?1:0; 
    wire [12:0] label = (b1==0)? 0:((m3 == 13'h1FFF)? label_cnt+1 :m3);

    // TODO：照規格寫你的邏輯
    always @(posedge clk) begin
        if(rst) begin
            done<=0;
            v1<=0;
            n_lab<=0;
            n_pair<=0;
            ovf<=0;
            dbg_valid<=0;
            dbg_label<=0;
            label_cnt <=0;
        end
        else if(start)begin
            done<=0;
            v1<=0;
            n_lab<=0;
            n_pair<=0;
            ovf<=0;
            dbg_valid<=0;
            dbg_label<=0;
            label_cnt <=0;
        end
        else begin
            v1 <=in_valid ;
            dbg_valid<= v1;
            x1<=in_x;
            y1<=in_y;//t+1拍算號時 要記錄上一步的x y
            b1<=in_b;

            if(is_new&&v1)begin
                label_cnt <= label_cnt +1;
            end

            if(v1)begin
                up_left_r <=up_r;
                up_r<= up_right_r;
                left_r <=label;

                //最後輸出tb要看的
                
                dbg_label <= label;
            end

        end
    end
    always @(posedge clk) begin //lb專屬動作
        if(in_valid) begin
            up_right_r<=lb[addr_lb] ;
        end
        if(v1) lb[x1]<=label;
        
    end
    



endmodule
