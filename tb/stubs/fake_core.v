// fake_core.v
// H8 - Fake core for count_ip verification
// 模擬 core 的控制訊號及 BRAM 寫入行為

module core (
    input             clk,
    input             rst,
    input             start,
    input             invert,

    output reg        done,
    output            ovf,
    output reg [31:0] cycles,

    // BRAM_IN
    output     [13:0] in_addr,
    input      [31:0] in_data,

    // BRAM_OUT
    output reg [13:0] out_addr,
    output reg [31:0] out_din,
    output reg        out_we
);

    // FSM 狀態定義
    localparam IDLE   = 2'd0;
    localparam WAIT   = 2'd1;
    localparam WRITE  = 2'd2;
    localparam FINISH = 2'd3;

    reg [1:0] state;

    // 等待及寫入計數器
    reg [6:0] wait_cnt;
    reg [1:0] write_cnt;

    // 假核心不讀取照片，也不會溢位
    assign in_addr = 14'd0;
    assign ovf     = 1'b0;

    always @(posedge clk) begin
        if (rst) begin
            state     <= IDLE;
            done      <= 1'b0;
            cycles    <= 32'd0;
            out_we    <= 1'b0;
            out_addr  <= 14'd0;
            out_din   <= 32'd0;
            wait_cnt  <= 7'd0;
            write_cnt <= 2'd0;
        end
        else begin
            // 預設關閉完成及寫入訊號
            done   <= 1'b0;
            out_we <= 1'b0;

            case (state)

                // 等待啟動
                IDLE: begin
                    if (start) begin
                        cycles    <= 32'd0;
                        wait_cnt  <= 7'd0;
                        write_cnt <= 2'd0;
                        state     <= WAIT;
                    end
                end

                // 模擬運算 100 拍
                WAIT: begin
                    cycles <= cycles + 32'd1;

                    if (wait_cnt == 7'd99) begin
                        state <= WRITE;
                    end
                    else begin
                        wait_cnt <= wait_cnt + 7'd1;
                    end
                end

                // 連續寫入 4 筆資料
                WRITE: begin
                    cycles   <= cycles + 32'd1;
                    out_we   <= 1'b1;
                    out_addr <= {12'd0, write_cnt};
                    out_din  <= 32'd0;

                    if (write_cnt == 2'd3) begin
                        state <= FINISH;
                    end
                    else begin
                        write_cnt <= write_cnt + 2'd1;
                    end
                end

                // 完成運算
                FINISH: begin
                    cycles <= cycles + 32'd1;
                    done   <= 1'b1;
                    state  <= IDLE;
                end

                default: begin
                    state <= IDLE;
                end

            endcase
        end
    end

endmodule