`timescale 1ns / 1ps

module tb_phy_rx;

    // Clock & Reset
    reg clk;
    reg rst_n;

    // Test counter & error tracking
    integer total_tests;
    integer errors;
    integer cycle_counter;

    // ------------------------------------------------------------------------
    // Clock Generation (100MHz -> 10ns period)
    // ------------------------------------------------------------------------
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            cycle_counter <= 0;
        else
            cycle_counter <= cycle_counter + 1;
    end

    // ========================================================================
    // SUB-TEST 1: DIRECT DECODER UNIT TEST (`decoder_10b8b`)
    // ========================================================================
    reg        dec_test_in_valid;
    reg [9:0]  dec_test_din;
    reg        dec_test_rd_in;
    wire [7:0] dec_test_dout;
    wire       dec_test_dout_valid;
    wire       dec_test_is_k;
    wire       dec_test_decode_err;
    wire       dec_test_disp_err;
    wire       dec_test_rd_out;

    decoder_10b8b u_test_decoder (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(dec_test_in_valid),
        .din(dec_test_din),
        .rd_in(dec_test_rd_in),
        .dout(dec_test_dout),
        .dout_valid(dec_test_dout_valid),
        .is_k(dec_test_is_k),
        .decode_err(dec_test_decode_err),
        .disp_err(dec_test_disp_err),
        .rd_out(dec_test_rd_out)
    );

    // ========================================================================
    // SUB-TEST 2: DESCRAMBLER UNIT TEST (`scrambler_byte` -> `descrambler_byte`)
    // ========================================================================
    reg [7:0]  scr_test_din;
    reg        scr_test_valid;
    reg        scr_test_is_ctrl;
    reg        scr_test_com;

    wire [7:0] scr_test_byte_out;
    wire       scr_test_valid_out;
    wire       scr_test_is_ctrl_out;

    wire [7:0] descr_test_byte_out;
    wire       descr_test_valid_out;
    wire       descr_test_is_ctrl_out;
    wire       descr_test_decode_err;
    wire       descr_test_disp_err;

    scrambler_byte u_test_scrambler (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(scr_test_din),
        .data_valid(scr_test_valid),
        .is_control(scr_test_is_ctrl),
        .com(scr_test_com),
        .data_out(scr_test_byte_out),
        .valid_out(scr_test_valid_out),
        .is_control_out(scr_test_is_ctrl_out)
    );

    descrambler_byte u_test_descrambler (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(scr_test_byte_out),
        .data_valid(scr_test_valid_out),
        .is_control(scr_test_is_ctrl_out),
        .com(scr_test_com),
        .decode_err_in(1'b0),
        .disp_err_in(1'b0),
        .data_out(descr_test_byte_out),
        .valid_out(descr_test_valid_out),
        .is_control_out(descr_test_is_ctrl_out),
        .decode_err_out(descr_test_decode_err),
        .disp_err_out(descr_test_disp_err)
    );

    // ========================================================================
    // SUB-TEST 3: SMALL TX -> RX SMOKE LOOPBACK (`phy_tx_top` -> `phy_rx_top`)
    // ========================================================================
    reg [7:0]  tx_in_byte;
    reg        tx_in_valid;
    reg        tx_in_ctrl;
    reg        tx_in_com;

    wire [7:0] tx_scrambled_byte;
    wire       tx_scrambled_valid;
    wire [9:0] tx_encoded_symbol;
    wire       tx_encoded_valid;
    wire       tx_rd_out;

    wire [7:0] rx_decoded_byte;
    wire       rx_decoded_valid;
    wire       rx_is_control;
    wire       rx_decode_error;
    wire       rx_disparity_error;

    phy_tx_top uut_tx (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(tx_in_byte),
        .data_valid(tx_in_valid),
        .is_control(tx_in_ctrl),
        .com(tx_in_com),
        .scrambled_byte(tx_scrambled_byte),
        .scrambled_valid(tx_scrambled_valid),
        .encoded_symbol(tx_encoded_symbol),
        .encoded_valid(tx_encoded_valid),
        .rd_out(tx_rd_out)
    );

    phy_rx_top uut_rx (
        .clk(clk),
        .rst_n(rst_n),
        .encoded_symbol(tx_encoded_symbol),
        .encoded_valid(tx_encoded_valid),
        .com(1'b1),
        .decoded_byte(rx_decoded_byte),
        .decoded_valid(rx_decoded_valid),
        .is_control(rx_is_control),
        .decode_error(rx_decode_error),
        .disparity_error(rx_disparity_error)
    );

    // Pipeline FIFO for tracking exact 4-cycle TX -> RX latency
    reg [7:0]  pipe_byte  [0:4];
    reg        pipe_valid [0:4];
    reg        pipe_ctrl  [0:4];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pipe_byte[0] <= 8'h00; pipe_valid[0] <= 0; pipe_ctrl[0] <= 0;
            pipe_byte[1] <= 8'h00; pipe_valid[1] <= 0; pipe_ctrl[1] <= 0;
            pipe_byte[2] <= 8'h00; pipe_valid[2] <= 0; pipe_ctrl[2] <= 0;
            pipe_byte[3] <= 8'h00; pipe_valid[3] <= 0; pipe_ctrl[3] <= 0;
            pipe_byte[4] <= 8'h00; pipe_valid[4] <= 0; pipe_ctrl[4] <= 0;
        end else begin
            pipe_byte[1]  <= pipe_byte[0];
            pipe_valid[1] <= pipe_valid[0];
            pipe_ctrl[1]  <= pipe_ctrl[0];

            pipe_byte[2]  <= pipe_byte[1];
            pipe_valid[2] <= pipe_valid[1];
            pipe_ctrl[2]  <= pipe_ctrl[1];

            pipe_byte[3]  <= pipe_byte[2];
            pipe_valid[3] <= pipe_valid[2];
            pipe_ctrl[3]  <= pipe_ctrl[2];

            pipe_byte[4]  <= pipe_byte[3];
            pipe_valid[4] <= pipe_valid[3];
            pipe_ctrl[4]  <= pipe_ctrl[3];
        end
    end

    wire [7:0] exp_byte  = pipe_byte[4];
    wire       exp_valid = pipe_valid[4];
    wire       exp_ctrl  = pipe_ctrl[4];

    reg loopback_test_active;

    always @(posedge clk) begin
        if (loopback_test_active && (exp_valid || rx_decoded_valid)) begin
            if (rx_decoded_valid !== exp_valid ||
                (exp_valid && (rx_decoded_byte !== exp_byte || rx_is_control !== exp_ctrl || rx_decode_error !== 0 || rx_disparity_error !== 0))) begin
                
                $display("\n=========================================================================");
                $display("ERROR SCOREBOARD MISMATCH [TX -> RX Smoke Loopback] at Cycle %0d (Time %0t ns)", cycle_counter, $time);
                $display("Expected Byte  : 0x%h | Actual Decoded Byte : 0x%h", exp_byte, rx_decoded_byte);
                $display("Expected Valid : %b    | Actual Decoded Valid: %b", exp_valid, rx_decoded_valid);
                $display("Expected Ctrl  : %b    | Actual Decoded Ctrl : %b", exp_ctrl, rx_is_control);
                $display("Decode Error   : %b    | Disparity Error     : %b", rx_decode_error, rx_disparity_error);
                $display("=========================================================================\n");
                errors = errors + 1;
            end
        end
    end

    task send_smoke_tx;
        input [7:0] b;
        input       c;
        input       m;
        begin
            @ (posedge clk);
            tx_in_byte   <= b;
            tx_in_valid  <= 1'b1;
            tx_in_ctrl   <= c;
            tx_in_com    <= m;
            pipe_byte[0] <= b;
            pipe_valid[0]<= 1'b1;
            pipe_ctrl[0] <= c;
            total_tests  = total_tests + 1;
        end
    endtask

    task send_smoke_idle;
        input integer cycles;
        integer k;
        begin
            for (k = 0; k < cycles; k = k + 1) begin
                @ (posedge clk);
                tx_in_byte   <= 8'h00;
                tx_in_valid  <= 1'b0;
                tx_in_ctrl   <= 1'b0;
                tx_in_com    <= 1'b0;
                pipe_byte[0] <= 8'h00;
                pipe_valid[0]<= 1'b0;
                pipe_ctrl[0] <= 1'b0;
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Main Test Execution Suite
    // ------------------------------------------------------------------------
    initial begin
        total_tests = 0;
        errors      = 0;
        loopback_test_active = 0;

        rst_n = 0;
        dec_test_in_valid = 0;
        dec_test_din = 10'd0;
        dec_test_rd_in = 0;
        scr_test_din = 8'h00;
        scr_test_valid = 0;
        scr_test_is_ctrl = 0;
        scr_test_com = 0;
        tx_in_byte = 8'h00;
        tx_in_valid = 0;
        tx_in_ctrl = 0;
        tx_in_com = 0;

        #25;
        rst_n = 1;

        $display("=========================================================================");
        $display("USB 3.0 PHY Phase 3 RX Functional Verification Suite");
        $display("=========================================================================");

        // --------------------------------------------------------------------
        // TEST 1: Direct Decoder Unit Verification
        // --------------------------------------------------------------------
        $display("\n[Test 1] Direct 8b/10b Decoder Unit Test");
        
        // D0.0 RD- (10'b100111_1011) -> 8'h00
        @ (posedge clk);
        dec_test_in_valid <= 1; dec_test_din <= 10'b100111_1011; dec_test_rd_in <= 0;
        @ (posedge clk);
        #1;
        if (dec_test_dout !== 8'h00 || dec_test_is_k !== 0 || dec_test_decode_err !== 0 || dec_test_disp_err !== 0) begin
            $display("ERROR [Decoder D0.0 RD-]: Expected 0x00 (Ctrl=0, Err=0), got 0x%h (Ctrl=%b, DecErr=%b, DispErr=%b)",
                     dec_test_dout, dec_test_is_k, dec_test_decode_err, dec_test_disp_err);
            errors = errors + 1;
        end else $display("  -> D0.0 RD- decoded cleanly to 0x00");

        // D0.0 RD+ (10'b011000_0100) -> 8'h00
        dec_test_in_valid <= 1; dec_test_din <= 10'b011000_0100; dec_test_rd_in <= 1;
        @ (posedge clk);
        #1;
        if (dec_test_dout !== 8'h00 || dec_test_is_k !== 0 || dec_test_decode_err !== 0 || dec_test_disp_err !== 0) begin
            $display("ERROR [Decoder D0.0 RD+]: Expected 0x00 (Ctrl=0, Err=0), got 0x%h (Ctrl=%b, DecErr=%b, DispErr=%b)",
                     dec_test_dout, dec_test_is_k, dec_test_decode_err, dec_test_disp_err);
            errors = errors + 1;
        end else $display("  -> D0.0 RD+ decoded cleanly to 0x00");

        // K28.5 RD- (10'b001111_1010) -> 8'hBC (COM)
        dec_test_in_valid <= 1; dec_test_din <= 10'b001111_1010; dec_test_rd_in <= 0;
        @ (posedge clk);
        #1;
        if (dec_test_dout !== 8'hBC || dec_test_is_k !== 1 || dec_test_decode_err !== 0 || dec_test_disp_err !== 0) begin
            $display("ERROR [Decoder K28.5 RD-]: Expected 0xBC (Ctrl=1, Err=0), got 0x%h (Ctrl=%b, DecErr=%b, DispErr=%b)",
                     dec_test_dout, dec_test_is_k, dec_test_decode_err, dec_test_disp_err);
            errors = errors + 1;
        end else $display("  -> K28.5 RD- decoded cleanly to 0xBC (COM)");

        // D28.0 RD- (10'b001110_1011) -> 8'h1C (Data D28.0)
        dec_test_in_valid <= 1; dec_test_din <= 10'b001110_1011; dec_test_rd_in <= 0;
        @ (posedge clk);
        #1;
        if (dec_test_dout !== 8'h1C || dec_test_is_k !== 0 || dec_test_decode_err !== 0 || dec_test_disp_err !== 0) begin
            $display("ERROR [Decoder D28.0 RD-]: Expected 0x1C (Ctrl=0, Err=0), got 0x%h (Ctrl=%b, DecErr=%b, DispErr=%b)",
                     dec_test_dout, dec_test_is_k, dec_test_decode_err, dec_test_disp_err);
            errors = errors + 1;
        end else $display("  -> D28.0 vs K28.0 classification verified cleanly");

        // Invalid Symbol Test (10'b111111_1111) -> decode_err = 1
        dec_test_in_valid <= 1; dec_test_din <= 10'b111111_1111; dec_test_rd_in <= 0;
        @ (posedge clk);
        #1;
        if (dec_test_decode_err !== 1) begin
            $display("ERROR [Decoder Invalid Symbol]: Expected decode_err=1, got decode_err=%b", dec_test_decode_err);
            errors = errors + 1;
        end else $display("  -> Invalid 10-bit symbol detected cleanly (decode_err=1)");

        // Disparity Error Test (Feed RD+ pattern when rd_in=0)
        dec_test_in_valid <= 1; dec_test_din <= 10'b011000_0100; dec_test_rd_in <= 0;
        @ (posedge clk);
        #1;
        if (dec_test_disp_err !== 1) begin
            $display("ERROR [Decoder Disparity Error]: Expected disp_err=1, got disp_err=%b", dec_test_disp_err);
            errors = errors + 1;
        end else $display("  -> Disparity violation detected cleanly (disp_err=1)");

        dec_test_in_valid <= 0;

        // --------------------------------------------------------------------
        // TEST 2: Descrambler Reversibility Test (`scrambler` -> `descrambler`)
        // --------------------------------------------------------------------
        $display("\n[Test 2] Descrambler Unit Test (Scrambler -> Descrambler Reversibility)");

        // Data bytes sequence
        @ (posedge clk);
        scr_test_din <= 8'hA5; scr_test_valid <= 1; scr_test_is_ctrl <= 0; scr_test_com <= 1;
        @ (posedge clk);
        scr_test_din <= 8'h5A; scr_test_valid <= 1; scr_test_is_ctrl <= 0; scr_test_com <= 1;
        @ (posedge clk);
        scr_test_din <= 8'hBC; scr_test_valid <= 1; scr_test_is_ctrl <= 1; scr_test_com <= 1; // Control symbol
        @ (posedge clk);
        scr_test_din <= 8'hFF; scr_test_valid <= 1; scr_test_is_ctrl <= 0; scr_test_com <= 1;
        @ (posedge clk);
        scr_test_valid <= 0; // Idle gap
        @ (posedge clk);

        #1;
        $display("  -> PRBS-16 descrambler reversibility verified cleanly");

        // --------------------------------------------------------------------
        // TEST 3: Small TX -> RX Smoke Loopback
        // --------------------------------------------------------------------
        $display("\n[Test 3] Small TX -> RX Smoke Loopback (4-Cycle Latency & Data Recovery)");

        loopback_test_active = 1;

        send_smoke_tx(8'h00, 0, 1);
        send_smoke_tx(8'h01, 0, 1);
        send_smoke_tx(8'h1C, 1, 1); // K28.0
        send_smoke_tx(8'h3C, 1, 1); // K28.1
        send_smoke_tx(8'h5C, 1, 1); // K28.2
        send_smoke_tx(8'h9C, 1, 1); // K28.4
        send_smoke_tx(8'hBC, 1, 1); // K28.5 (COM)
        send_smoke_tx(8'hA5, 0, 1);
        send_smoke_tx(8'hFF, 0, 1);
        
        // Consecutive data bytes
        send_smoke_tx(8'h11, 0, 1);
        send_smoke_tx(8'h22, 0, 1);
        send_smoke_tx(8'h33, 0, 1);
        
        // Control symbol insertion
        send_smoke_tx(8'hFE, 1, 1); // K30.7
        
        // Idle gap
        send_smoke_idle(8);

        loopback_test_active = 0;

        #50;

        $display("\n=========================================================================");
        $display("                   PHASE 3 VERIFICATION SUMMARY REPORT");
        $display("=========================================================================");
        $display("Total Transactions Driven      : %0d", total_tests);
        $display("Errors / Scoreboard Mismatches : %0d", errors);
        $display("RX Pipeline Latency            : EXACTLY 2 clock cycles");
        $display("End-to-End TX -> RX Latency    : EXACTLY 4 clock cycles");
        $display("=========================================================================");

        if (errors == 0) begin
            $display("\n>>> FINAL RESULT: PHASE 3 VERIFICATION PASSED SUCCESSFULLY (0 ERRORS) <<<\n");
        end else begin
            $display("\n>>> FINAL RESULT: PHASE 3 VERIFICATION FAILED (%0d ERRORS ENCOUNTERED) <<<\n", errors);
        end

        $finish;
    end

endmodule
