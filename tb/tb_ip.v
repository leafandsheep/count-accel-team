`timescale 1ns/1ps

module tb_ip;

    reg clk=0, resetn=0;
    always #5 clk=~clk;

    reg [3:0] awaddr=0, araddr=0;
    reg [31:0] wdata=0, in_dout;
    reg awvalid=0, wvalid=0, bready=0;
    reg arvalid=0, rready=0;

    wire awready, wready, bvalid;
    wire arready, rvalid;
    wire in_en, out_en;
    wire [31:0] rdata, in_addr, out_addr, out_din;
    wire [3:0] out_we;

    reg [31:0] mem_in[0:16383];
    reg [31:0] mem_out[0:16383];
    reg [31:0] gold[0:16383];
    reg [31:0] cfg[0:2];

    localparam GUARD = 32'hDEADBEEF;

    string img, img2, path;
    integer errors;

    // Device Under Test
    count_ip dut (
        .s_axi_aclk(clk),
        .s_axi_aresetn(resetn),

        .s_axi_awaddr(awaddr),
        .s_axi_awvalid(awvalid),
        .s_axi_awready(awready),

        .s_axi_wdata(wdata),
        .s_axi_wstrb(4'hF),
        .s_axi_wvalid(wvalid),
        .s_axi_wready(wready),

        .s_axi_bvalid(bvalid),
        .s_axi_bready(bready),

        .s_axi_araddr(araddr),
        .s_axi_arvalid(arvalid),
        .s_axi_arready(arready),

        .s_axi_rdata(rdata),
        .s_axi_rvalid(rvalid),
        .s_axi_rready(rready),

        .bram_in_addr(in_addr),
        .bram_in_en(in_en),
        .bram_in_dout(in_dout),

        .bram_out_addr(out_addr),
        .bram_out_en(out_en),
        .bram_out_we(out_we),
        .bram_out_din(out_din),
        .bram_out_dout(32'd0)
    );

    // BRAM model
    always @(posedge clk) begin
        if (in_en)
            in_dout <= mem_in[in_addr >> 2];

        if (out_en && out_we == 4'hF)
            mem_out[out_addr >> 2] <= out_din;
    end

    // AXI write task
    task axi_write(input [3:0] a, input [31:0] d);
        begin
            @(posedge clk);
            awaddr  <= a;
            wdata   <= d;
            awvalid <= 1;
            wvalid  <= 1;
            bready  <= 1;

            @(posedge clk);
            while ({awready,wready} !== 2'b11)
                @(posedge clk);

            awvalid <= 0;
            wvalid  <= 0;

            while (bvalid !== 1'b1)
                @(posedge clk);

            @(posedge clk);
            bready <= 0;
        end
    endtask

    // AXI read task
    task axi_read(input [3:0] a, output [31:0] d);
        begin
            @(posedge clk);
            araddr  <= a;
            arvalid <= 1;
            rready  <= 1;

            @(posedge clk);
            while (arready !== 1'b1)
                @(posedge clk);

            arvalid <= 0;

            while (rvalid !== 1'b1)
                @(posedge clk);

            d = rdata;

            @(posedge clk);
            rready <= 0;
        end
    endtask

    // Compare expected and actual values
    task check(
        input string field,
        input [31:0] expected,
        input [31:0] actual
    );
        begin
            if (actual !== expected) begin
                if (errors < 5)
                    $display("%s expected=%08h actual=%08h",
                             field,expected,actual);
                errors = errors + 1;
            end
        end
    endtask

    // Missing test data
    task missing;
        begin
            $display("FAIL tb_ip %s (測資沒讀到，先跑 python3 tb/gen_ip_data.py)",img);
            $finish;
        end
    endtask

    // Run one image
    task run_image(input bit first);

        integer k, words, polls;
        reg [31:0] val, status, cycles;

        begin
            errors = 0;

            // Initialize memory
            for (k=0; k<16384; k=k+1) begin
                mem_in[k]  = 'x;
                gold[k]    = 'x;
                mem_out[k] = GUARD;
            end

            for (k=0; k<3; k=k+1)
                cfg[k] = 'x;

            // Load configuration
            path = $sformatf("tb/data/%s/ip_cfg.hex",img);
            $readmemh(path,cfg);

            if (^{cfg[0],cfg[1],cfg[2]} === 1'bx)
                missing;

            words = cfg[1];

            if (words < 4 || words > 12292)
                missing;

            // Load input and golden data
            path = $sformatf("tb/data/%s/ip_in.hex",img);
            $readmemh(path,mem_in);

            path = $sformatf("tb/data/%s/ip_out.hex",img);
            $readmemh(path,gold,0,words-1);

            // Prevent false PASS
            for (k=0; k<16384; k=k+1)
                if (^mem_in[k] === 1'bx)
                    missing;

            for (k=0; k<words; k=k+1)
                if (^gold[k] === 1'bx)
                    missing;

            // Reset and read-only checks
            if (first) begin
                axi_read(4'h4,val);
                check("STATUS reset",0,val);

                axi_write(4'hC,32'hFFFFFFFF);
                axi_read(4'hC,val);
                check("CYCLES RO",0,val);
            end

            // CONFIG
            axi_write(4'h8,cfg[0]);
            axi_read(4'h8,val);
            check("CONFIG",cfg[0],val);

            // Start
            axi_write(4'h0,1);
            axi_read(4'h0,val);
            check("CTRL",1,val);

            // Poll STATUS
            polls = 0;
            status = 0;

            while (status[0] !== 1'b1) begin

                if (polls >= 200000) begin
                    $display("FAIL tb_ip %s (timeout)",img);
                    $finish;
                end

                axi_read(4'h4,status);
                polls = polls + 1;
            end

            // Read cycles
            axi_read(4'hC,cycles);

            // Clear CTRL and check done
            axi_write(4'h0,0);
            axi_read(4'h4,val);
            check("done clear",0,val[0]);

            // Check overflow
            check("ovf",cfg[2],status[1]);

            // Check BRAM output and guard words
            for (k=0; k<16384; k=k+1) begin
                val = (k<words) ? gold[k] : GUARD;

                if (mem_out[k] !== val)
                    check($sformatf("BRAM_OUT[%0d]",k),
                          val,mem_out[k]);
            end

            // Print results
            $display("%s n_lab=%0d n_pair=%0d t=%0d words=%0d CYCLES=%0d polls=%0d",
                     img,gold[0],gold[1],gold[2],
                     words,cycles,polls);

            if (errors == 0)
                $display("PASS tb_ip %s",img);
            else
                $display("FAIL tb_ip %s (%0d mismatches)",
                         img,errors);
        end
    endtask

    // Main simulation
    initial begin

        if (!$value$plusargs("IMG=%s",img))
            img = "coins";

        repeat(3) @(posedge clk);

        @(negedge clk);
        resetn = 1;

        run_image(1);

        // Second image without reset
        if ($value$plusargs("IMG2=%s",img2)) begin
            img = img2;
            run_image(0);
        end

        $finish;
    end

    // Global watchdog
    initial begin
        #20_000_000;
        $display("FAIL tb_ip %s (timeout)",img);
        $finish;
    end

endmodule
