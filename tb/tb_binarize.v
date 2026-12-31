`timescale 1ns/1ps

module tb_binarize;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst;
    reg start;
    reg [7:0] t;
    reg invert;
    reg in_valid;
    reg [7:0] in_g;

    wire out_valid;
    wire out_b;
    wire [6:0] out_y;
    wire [6:0] out_x;

    binarize_stage dut (
        .clk(clk),
        .rst(rst),
        .start(start),
        .t(t),
        .invert(invert),
        .in_valid(in_valid),
        .in_g(in_g),
        .out_valid(out_valid),
        .out_b(out_b),
        .out_y(out_y),
        .out_x(out_x)
    );

    // Test data and golden answers
    reg [7:0] din [0:16383];
    reg [7:0] tt [0:0];
    reg [0:0] inv [0:0];
    reg [0:0] gold [0:16383];

    // Captured output
    reg [0:0] got [0:16383];
    reg [13:0] gotyx [0:16383];

    string img;
    string suffix;

    integer gaps;
    integer seed;
    integer i;
    integer oc;
    integer errors;
    integer shown;
    integer read_errors;
    integer rv;

    reg collecting;

    // Collect outputs according to out_valid.
    // Do not assume any fixed pipeline latency.
    always @(posedge clk) begin
        if (!rst && collecting) begin
            if (out_valid === 1'b1) begin
                if (oc < 16384) begin
                    got[oc] = out_b;
                    gotyx[oc] = {out_y, out_x};
                end
                oc = oc + 1;
            end
            else if (out_valid !== 1'b0) begin
                errors = errors + 1;
                $display("ERROR: out_valid contains X/Z");
            end
        end
    end

    initial begin

        // Configuration
        if (!$value$plusargs("IMG=%s", img))
            img = "coins";

        if (!$value$plusargs("GAPS=%d", gaps))
            gaps = 0;

        if (gaps == 1)
            suffix = " (GAPS)";
        else
            suffix = "";

        seed = 12345;
        oc = 0;
        errors = 0;
        shown = 0;
        read_errors = 0;
        collecting = 0;

        rst = 1;
        start = 0;
        in_valid = 0;
        in_g = 0;
        t = 0;
        invert = 0;

        // Load all four required files
        $readmemh(
            {"tb/data/", img, "/binarize_in.hex"}, din
        );

        $readmemh(
            {"tb/data/", img, "/binarize_in_t.hex"}, tt
        );

        $readmemh(
            {"tb/data/", img, "/binarize_in_inv.hex"}, inv
        );

        $readmemh(
            {"tb/data/", img, "/binarize_out.hex"}, gold
        );

        // Reject missing files or unknown data
        if ((^tt[0]) === 1'bx)
            read_errors = read_errors + 1;

        if ((^inv[0]) === 1'bx)
            read_errors = read_errors + 1;

        for (i = 0; i < 16384; i = i + 1) begin
            if ((^din[i]) === 1'bx)
                read_errors = read_errors + 1;

            if ((^gold[i]) === 1'bx)
                read_errors = read_errors + 1;
        end

        if (read_errors != 0) begin
            $display("ERROR: 答案檔沒讀到或含 X");
            $display(
                "FAIL tb_binarize %s%s (read error)",
                img, suffix
            );
            $finish;
        end

        // Set threshold and inversion before reset release
        t = tt[0];
        invert = inv[0];

        // Synchronous active-high reset
        repeat (3) @(negedge clk);
        rst = 0;

        // Send five dummy pixels before start
        for (i = 0; i < 5; i = i + 1) begin
            @(negedge clk);
            in_valid = 1;
            in_g = $random(seed);
        end

        // Drain previous outputs
        @(negedge clk);
        in_valid = 0;

        repeat (32) @(negedge clk);

        // Start a new frame
        start = 1;

        @(negedge clk);
        start = 0;
        collecting = 1;

        // Send 16384 valid pixels
        i = 0;

        while (i < 16384) begin

            rv = $random(seed);

            if ((gaps == 1) &&
                (($unsigned(rv) % 100) < 30)) begin

                // Random invalid cycle
                in_valid = 0;
                in_g = $random(seed);

            end
            else begin

                // Valid pixel
                in_valid = 1;
                in_g = din[i];
                i = i + 1;

            end

            @(negedge clk);
        end

        // Drain the pipeline
        in_valid = 0;
        in_g = 0;

        repeat (32) @(negedge clk);

        collecting = 0;

        // Check total output count
        if (oc != 16384) begin
            errors = errors + 1;
            $display(
                "COUNT ERROR: expected=16384 actual=%0d",
                oc
            );
        end

        // Compare pixel values and coordinates
        for (i = 0; i < 16384; i = i + 1) begin

            if ((got[i] !== gold[i]) ||
                (gotyx[i] !== i[13:0])) begin

                errors = errors + 1;

                if (shown < 5) begin
                    $display(
                        "idx=%0d expected b=%b y=%0d x=%0d actual b=%b y=%0d x=%0d",
                        i,
                        gold[i],
                        i >> 7,
                        i & 127,
                        got[i],
                        gotyx[i][13:7],
                        gotyx[i][6:0]
                    );

                    shown = shown + 1;
                end
            end
        end

        // Final result
        if (errors == 0)
            $display(
                "PASS tb_binarize %s%s",
                img, suffix
            );
        else
            $display(
                "FAIL tb_binarize %s%s (%0d mismatches)",
                img, suffix, errors
            );

        $finish;
    end

    // Simulation timeout
    initial begin
        #10_000_000;
        $display(
            "FAIL tb_binarize %s%s (timeout)",
            img, suffix
        );
        $finish;
    end

endmodule
