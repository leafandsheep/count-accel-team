// ============================================================
// H5: Binarize Stage
// 1-cycle pipeline
// ============================================================

module binarize_stage (
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire [7:0] t,
    input  wire       invert,
    input  wire       in_valid,
    input  wire [7:0] in_g,
    output reg        out_valid,
    output reg        out_b,
    output reg  [6:0] out_y,
    output reg  [6:0] out_x
);

    // 14-bit pixel position counter
    reg [13:0] k;

    always @(posedge clk) begin
        if (rst) begin
            k         <= 14'd0;
            out_valid <= 1'b0;
            out_b     <= 1'b0;
            out_y     <= 7'd0;
            out_x     <= 7'd0;
        end
        else begin
            // Valid follows the input by one clock cycle
            out_valid <= in_valid;

            // Process one pixel only when input is valid
            if (in_valid) begin
                out_b <= (in_g > t) ^ invert;

                // Current pixel coordinates
                out_y <= k[13:7];
                out_x <= k[6:0];
            end

            // Start a new image and reset coordinates
            if (start) begin
                k <= 14'd0;
            end
            else if (in_valid) begin
                k <= k + 14'd1;
            end
        end
    end

endmodule
