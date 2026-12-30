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
    input  wire [11:0] st_addr,      // 讀統計表：給 L−1 → 下一拍 st_data 是第 L 號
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

    reg v2,is_new2;
    reg [6:0] x2,y2;
    reg [12:0] label2; //第二拍元素有這些

    reg [42:0] st_mem [4095:0];

    reg [0:0] lastpr_v;//是否有最新pair
    reg [25:0] last_pr;

    reg [7:0] wp;//用來算寫第幾個bank

    reg [25:0]bank0[0:63];
    reg [25:0]bank1[0:63];
    reg [25:0]bank2[0:63];
    reg [25:0]bank3[0:63];

    reg [25:0] pr_mem[0:4095];

    reg fin;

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
    //pair那段要完整排序
    // 排序網路：4 個鄰居（已遮罩、0 換全 1）→ s0 ≤ s1 ≤ s2 ≤ s3
    // 第一層：兩兩一組
    wire c1 = (la_ul < la_u);
    wire [12:0] a_mn1 = c1 ? la_ul : la_u;
    wire [12:0] a_mx1 = c1 ? la_u  : la_ul;
    wire c2 = (la_ur < la_l);
    wire [12:0] a_mn2 = c2 ? la_ur : la_l;
    wire [12:0] a_mx2 = c2 ? la_l  : la_ur;
    // 第二層：min 跟 min 比、max 跟 max 比
    wire c3 = (a_mn1 < a_mn2);
    wire [12:0] s0    = c3 ? a_mn1 : a_mn2;   // 小的小
    wire [12:0] b_mn  = c3 ? a_mn2 : a_mn1;   // 大的小
    wire c4 = (a_mx1 < a_mx2);
    wire [12:0] b_mx  = c4 ? a_mx1 : a_mx2;   // 小的大
    wire [12:0] s3    = c4 ? a_mx2 : a_mx1;   // 大的大
    // 第三層：中間兩個
    wire c5 = (b_mn < b_mx);
    wire [12:0] s1    = c5 ? b_mn : b_mx;
    wire [12:0] s2    = c5 ? b_mx : b_mn;

    wire[0:0]p1 = (v1&&b1&&s1!=s0&&s1!=13'h1FFF);
    wire[0:0]p2 = (v1&&b1&&s2!=s1&&s2!=13'h1FFF);
    wire[0:0]p3 = (v1&&b1&&s3!=s2&&s3!=13'h1FFF);

    //接下來取第一對pr做排除重複
    wire[25:0]first_pr =(p1)?{s0,s1} :(p2?{s0,s2}:{s0,s3});     
    wire[0:0] first_pr_equal_last_pr = (first_pr==last_pr&&lastpr_v)?1:0; //判pair是否重複寫入

    wire[0:0]q1 = (p1&&!first_pr_equal_last_pr)?1:0;
    wire[0:0]q2 = (p2&&(p1||!first_pr_equal_last_pr))?1:0;
    wire[0:0]q3 = (p3&&(p1||p2||!(first_pr_equal_last_pr)))?1:0;//q是最終寫入的flag
    wire [25:0] last_new = p3 ? {s0,s3} : (p2 ? {s0,s2} : {s0,s1});

    wire [25:0] e0 = q1 ? {s0,s1} : (q2 ? {s0,s2} : {s0,s3});
    wire [25:0] e1 = (q1 && q2) ? {s0,s2} : {s0,s3};
    wire [25:0] e2 = {s0,s3};
    wire [1:0]  nq = q1 + q2 + q3;

    //各自bank的輸入端
    wire [1:0]  bk0_d   = 2'd0 - wp[1:0];
    wire        bk0_en  = (bk0_d < nq);
    wire [5:0]  bk0_row = wp[7:2] + (2'd0 < wp[1:0]);
    wire [25:0] bk0_dat = (bk0_d == 0) ? e0 : ((bk0_d == 1) ? e1 : e2);

    wire [1:0]  bk1_d   = 2'd1 - wp[1:0];
    wire        bk1_en  = (bk1_d < nq);
    wire [5:0]  bk1_row = wp[7:2] + (2'd1 < wp[1:0]);
    wire [25:0] bk1_dat = (bk1_d == 0) ? e0 : ((bk1_d == 1) ? e1 : e2);

    wire [1:0]  bk2_d   = 2'd2 - wp[1:0];
    wire        bk2_en  = (bk2_d < nq);
    wire [5:0]  bk2_row = wp[7:2] + (2'd2 < wp[1:0]);
    wire [25:0] bk2_dat = (bk2_d == 0) ? e0 : ((bk2_d == 1) ? e1 : e2);

    wire [1:0]  bk3_d   = 2'd3 - wp[1:0];
    wire        bk3_en  = (bk3_d < nq);
    wire [5:0]  bk3_row = wp[7:2] + (2'd3 < wp[1:0]);
    wire [25:0] bk3_dat = (bk3_d == 0) ? e0 : ((bk3_d == 1) ? e1 : e2);

    reg [7:0]  rp;                 // 佇列讀指標
    reg        rv;                 // 上一拍有讀一筆（這拍 bank 讀出口的值有效）
    reg [1:0]  rsel;               // 上一拍讀的是哪個 bank
    reg [25:0] bq0, bq1, bq2, bq3; // 4 個 bank 的讀出口

    wire [25:0] rd_pr = (rsel == 2'd0) ? bq0 :
                    (rsel == 2'd1) ? bq1 :
                    (rsel == 2'd2) ? bq2 : bq3;

    wire is_new = (b1 ==1&& m3 == 13'h1FFF)?1:0; 
    wire [12:0] label = (b1==0)? 0:((m3 == 13'h1FFF)? label_cnt+1 :m3);

    wire [14:0] obj_area = st_data[42:28];
    wire [6:0] obj_xmin = st_data[27:21];
    wire [6:0] obj_xmax = st_data[20:14];
    wire [6:0] obj_ymin = st_data[13:7];
    wire [6:0] obj_ymax = st_data[6:0]; //從st_mem讀出的單次 用以更新

    wire [14:0] new_area = obj_area+1;
    wire [6:0] new_xmin = (obj_xmin>x2)?x2:obj_xmin;
    wire [6:0] new_xmax = (obj_xmax<x2)?x2:obj_xmax;
    wire [6:0] new_ymin = (obj_ymin>y2)?y2:obj_ymin;
    wire [6:0] new_ymax = (obj_ymax<y2)?y2:obj_ymax;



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
            v2<=0;
            lastpr_v <=0;
            last_pr <=0;
            wp<=0;
            rp<=0;
            rv<=0;
            fin<=0;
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
            v2<=0;lastpr_v <=0;
            last_pr <=0;
            wp<=0;
            rp<=0;
            rv<=0;
            fin<=0;
        end
        else begin
            v1 <=in_valid ;
            dbg_valid<= v1;
            x1<=in_x;
            y1<=in_y;//t+1拍算號時 要記錄上一步的x y
            b1<=in_b;
            v2<=v1;

            if(is_new&&v1)begin
                label_cnt <= label_cnt +1; 

            end
            n_lab<= label_cnt; //done完成後才讀真正地
            if(v1)begin
                up_left_r <=up_r;
                up_r<= up_right_r;
                left_r <=label;

                //最後輸出tb要看的
                
                dbg_label <= label;
 
                is_new2<=is_new;
                x2<=x1;
                y2<=y1;
                label2<=label;
                wp<=wp+nq;

                if(p1||p2||p3)begin
                    lastpr_v<=1;
                    last_pr<=last_new;
                end
            end

            // 佇列讀：不空就讀第 rp 格，下一拍 bq 出來
            rv <= (wp != rp);
            if (wp != rp) begin
                rp   <= rp + 1;
                rsel <= rp[1:0];
            end

            if(rv&&n_pair<4096)begin
                n_pair<=n_pair+1;
            end
            if(rv&&n_pair>4095)begin
                ovf <=1;
            end
            
            // done：最後一格做完 + 佇列空 + 沒有讀到一半的對 → 舉一拍
            if (v2 && x2 == 7'd127 && y2 == 7'd127) fin <= 1;
            done <= fin && (wp == rp) && !rv;
            if (fin && (wp == rp) && !rv) fin <= 0;



        end
    end
    always @(posedge clk) begin //lb專屬動作
        if(in_valid) begin
            up_right_r<=lb[addr_lb] ;
        end
        if(v1) lb[x1]<=label;
    end
    always @(posedge clk ) begin//st_mem專屬
        if(!v1)begin
            st_data <= st_mem[st_addr];
                
        end
        if(v1&&(label!=0))begin
            if(v2&&label==label2)begin
                if(is_new2) st_data<={15'd1,x2,x2,y2,y2};
                else st_data <= {new_area,new_xmin,new_xmax,new_ymin,new_ymax};
            end
            else st_data<=st_mem[label-1];
        end
        if(v2&&(label2!=0))begin
            if(is_new2==1)begin
                st_mem[label2-1]<={15'd1,x2,x2,y2,y2};
            end
            

            else st_mem[label2-1]<={new_area,new_xmin,new_xmax,new_ymin,new_ymax};
        end
    end
    always @(posedge clk)begin //bank拉入專屬
        if(bk0_en) bank0[bk0_row] <= bk0_dat;
        if(bk1_en) bank1[bk1_row] <= bk1_dat;
        if(bk2_en) bank2[bk2_row] <= bk2_dat;
        if(bk3_en) bank3[bk3_row] <= bk3_dat;

        bq0 <= bank0[rp[7:2]];
        bq1 <= bank1[rp[7:2]];
        bq2 <= bank2[rp[7:2]];
        bq3 <= bank3[rp[7:2]];
    end

    always @(posedge clk)begin //bank拉入專屬
        if(rv&&n_pair<4096)begin
            pr_mem[n_pair]<=rd_pr;
        end
        pr_data<=pr_mem[pr_addr];
    end


endmodule
