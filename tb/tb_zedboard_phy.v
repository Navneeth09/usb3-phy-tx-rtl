`timescale 1ns / 1ps

module tb_zedboard_phy;

    reg        clk_100mhz;
    reg        ext_rst_n;
    reg  [7:0] sw_data_in;
    reg        btn_control;
    reg        btn_send;
    reg        sw_auto_mode;

    wire [4:0] led_recovered_byte;
    wire       led_valid;
    wire       led_match;
    wire       led_error;

    integer    errors;
    integer    auto_checks;
    integer    manual_checks;
    integer    i;
    reg  [7:0] exp_byte;

    // 100 MHz clock
    initial begin
        clk_100mhz = 1'b0;
        forever #5 clk_100mhz = ~clk_100mhz;
    end

    // Override AUTO_TIMER_MAX to 8 cycles for fast simulation
    zedboard_phy_top #(
        .AUTO_TIMER_MAX(8)
    ) dut (
        .clk_100mhz(clk_100mhz),
        .ext_rst_n(ext_rst_n),
        .sw_data_in(sw_data_in),
        .btn_control(btn_control),
        .btn_send(btn_send),
        .sw_auto_mode(sw_auto_mode),
        .led_recovered_byte(led_recovered_byte),
        .led_valid(led_valid),
        .led_match(led_match),
        .led_error(led_error)
    );

    task send_manual;
        input [7:0] data_val;
        input       ctrl_val;
        input       expect_err;
        begin
            @(posedge clk_100mhz);
            sw_data_in  <= data_val;
            btn_control <= ctrl_val;
            btn_send    <= 1'b0;
            // Wait 2 cycles for sw_sync / ctrl_sync to settle before rising edge on btn_send
            @(posedge clk_100mhz);
            @(posedge clk_100mhz);
            btn_send    <= 1'b1;
            @(posedge clk_100mhz);
            @(posedge clk_100mhz);
            btn_send    <= 1'b0;
            // Wait for 2-FF sync + 4-cycle TX/RX loopback + LED register
            repeat (10) @(posedge clk_100mhz);
            #1;
            if (expect_err) begin
                if (led_error !== 1'b1 || led_match !== 1'b0) begin
                    $display("ERROR [Manual Invalid-K 0x%h] Expected led_error=1, led_match=0; got err=%b, match=%b",
                             data_val, led_error, led_match);
                    errors = errors + 1;
                end else begin
                    manual_checks = manual_checks + 1;
                end
            end else begin
                if (led_valid !== 1'b1 || led_match !== 1'b1 || led_error !== 1'b0 || led_recovered_byte !== data_val[4:0]) begin
                    $display("ERROR [Manual 0x%h ctrl=%b] valid=%b match=%b err=%b led[4:0]=%b (exp %b)",
                             data_val, ctrl_val, led_valid, led_match, led_error, led_recovered_byte, data_val[4:0]);
                    errors = errors + 1;
                end else begin
                    manual_checks = manual_checks + 1;
                end
            end
        end
    endtask

    initial begin
        errors        = 0;
        auto_checks   = 0;
        manual_checks = 0;
        ext_rst_n     = 1'b0;
        sw_data_in    = 8'h00;
        btn_control   = 1'b0;
        btn_send      = 1'b0;
        sw_auto_mode  = 1'b0;

        repeat (5) @(posedge clk_100mhz);
        ext_rst_n = 1'b1;
        repeat (5) @(posedge clk_100mhz);

        // 1. Manual Mode Tests: Data, Valid K28.5, Invalid K-code (0x0F), Recovery
        $display("[ZedBoard TB] Testing Manual Mode (Data, Valid K28.5, Invalid-K 0x0F, Recovery)...");
        send_manual(8'hA5, 1'b0, 1'b0);
        send_manual(8'hBC, 1'b1, 1'b0);
        send_manual(8'h0F, 1'b1, 1'b1); // Invalid K-code must trigger led_error=1
        send_manual(8'h5A, 1'b0, 1'b0); // Must recover cleanly

        // 2. Auto Mode Tests: Run through 36 auto pulses (crosses 0x0F and 0x1F twice)
        $display("[ZedBoard TB] Testing Auto Mode across 36 pulses (including 4'hF K-code slots)...");
        @(posedge clk_100mhz);
        sw_auto_mode <= 1'b1;

        for (i = 0; i < 36; i = i + 1) begin
            // Wait for each rx_decoded_valid pulse inside DUT, then verify LEDs 1 cycle later
            @(posedge dut.rx_decoded_valid);
            @(posedge clk_100mhz);
            #1;
            if (led_valid !== 1'b1 || led_match !== 1'b1 || led_error !== 1'b0) begin
                $display("ERROR [Auto Pulse %0d] led_valid=%b led_match=%b led_error=%b led_byte=0x%h",
                         i, led_valid, led_match, led_error, led_recovered_byte);
                errors = errors + 1;
            end else begin
                auto_checks = auto_checks + 1;
            end
        end

        $display("=========================================================================");
        $display("ZEDBOARD TOP WRAPPER VERIFICATION: manual=%0d, auto=%0d, errors=%0d",
                 manual_checks, auto_checks, errors);
        if (errors == 0)
            $display("FINAL ZEDBOARD TOP WRAPPER RESULT: PASS");
        else
            $display("FINAL ZEDBOARD TOP WRAPPER RESULT: FAIL");
        $display("=========================================================================");
        $finish;
    end

endmodule
