// otsu_stage.v —— H4 卡
// 規格：docs/specs/SPEC_H4_otsu.md
// 組長給的框架：下面的 module 宣告（port 名稱、方向、位寬）照合約 docs/02_合約_最終port.md，**一字不差，不要改**。
// output 要宣告成 reg 或 wire 你自己決定（改 reg/wire 可以，改名字、位寬不行）。
// 接誰、輸出到哪：看接線圖 docs/wiring.html（點你的方塊）。

module otsu_stage (
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    output reg  [7:0]  h_addr,
    input  wire [14:0] h_data,
    input  wire [21:0] S_total,
    output reg  [7:0]  t,
    output reg         done
);

    // TODO：照規格寫你的邏輯
    reg [2:0]state;
    reg [21:0] s0;
    reg [14:0] w0;
    reg [7:0] i;//蜀道第幾格
    reg [36:0] D_r;
    reg [73:0] D_sq;     // 37+37
    reg [73:0] UP_max;   // 存 D_sq，位寬跟著 D_sq
    reg [29:0] Down_max; // 存 w0*w1，15+15 bit
    reg [29:0] w01;      // W0*W1
    reg [103:0] lhs;     // D_sq*Down_max，74+30
    reg [103:0] rhs;     // w01*UP_max，30+74

    localparam IDLE=0, A=1, B=2, C=3, D=4, E=5, F=6, G=7;

    wire [21:0]s1 = S_total - s0;
    wire [14:0] w1 = 128*128-w0;
    
    always @(posedge clk ) begin
        if(rst||start)begin
            i<=0;
            
            if(start&&!rst) state<=A;
            else state<=0;
            s0<=0;
            w0<=0;    
            D_r<=0;
            D_sq<=0;
            UP_max<=0;
            Down_max<=1;
            done<=0;
            t<=0;
        end
        else begin
            case(state)
            IDLE: begin
                state<=IDLE;
                done<=0;
            end 
            A:begin
                h_addr<=i;
                state<=B;

            end
            B:begin
                state<=C;//等一拍 拿到h_data
            end

            C:begin
                s0<=s0+i*h_data;
                w0<=w0+h_data;
                
                

                state<=D;
            end
            D:begin
                D_r<=s1*w0-s0*w1;
                state<=E;
                w01<= w0*w1;
            end
            E:begin
                D_sq<=D_r*D_r;
                state<=F;
            end
            F:begin
                lhs<= D_sq*Down_max;
                rhs<= w01*UP_max;
                state<=G;
            end

            G:begin
                if(lhs>rhs)begin
                    
                   Down_max<=w01;
                   UP_max<=D_sq; 
                   t<=i;
                end
                if(i  ==255) begin
                    state<=IDLE;
                    done<=1;
                end
                
                else begin
                    state<=A;
                    i<=i+1;
                end
                
            end
            endcase
        end
    end




endmodule

