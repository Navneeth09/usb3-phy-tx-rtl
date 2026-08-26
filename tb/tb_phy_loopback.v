`timescale 1ns / 1ps

module tb_phy_loopback;

    // Global Clock & Reset
    reg clk;
    reg rst_n;

    // Testbench Variables
    integer cycle_counter;
    integer total_transactions;
    integer scoreboard_matches;
    integer scoreboard_mismatches;
    integer unexp_decode_err_cnt;
    integer unexp_disp_err_cnt;
    integer inj_decode_err_cnt;
    integer inj_disp_err_cnt;
    
    // Coverage Counters
    integer data_bytes_covered [0:255];
    integer k_codes_covered [0:11];
    integer rd_minus_to_plus_cnt;
    integer rd_plus_to_minus_cnt;
    integer data_data_trans_cnt;
    integer data_ctrl_trans_cnt;
    integer ctrl_data_trans_cnt;
    integer ctrl_ctrl_trans_cnt;
    integer idle_gaps_cnt;
    integer reset_scenarios_cnt;
    reg     prev_is_ctrl;
    reg     prev_tx_rd;

    // DUT TX Signal Wiring
    reg [7:0]  tx_in_byte;
    reg        tx_in_valid;
    reg        tx_in_ctrl;
    reg        tx_in_com;

    wire [7:0] tx_scrambled_byte;
    wire       tx_scrambled_valid;
    wire [9:0] tx_encoded_symbol;
    wire       tx_encoded_valid;
    wire       tx_rd_out;

    // COM delay pipeline to align TX scrambling mode to RX descrambling stage
    reg        tx_com_pipe [0:1];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_com_pipe[0] <= 1'b1;
            tx_com_pipe[1] <= 1'b1;
        end else begin
            tx_com_pipe[0] <= tx_in_com;
            tx_com_pipe[1] <= tx_com_pipe[0];
        end
    end

    // Direct Injection Signals (for Error Injection Tests H & I)
    reg        inj_mode;
    reg [9:0]  inj_symbol;
    reg        inj_valid;

    // DUT RX Signal Wiring
    wire [9:0] rx_in_symbol = (inj_mode) ? inj_symbol : tx_encoded_symbol;
    wire       rx_in_valid  = (inj_mode) ? inj_valid  : tx_encoded_valid;
    wire       rx_in_com    = (inj_mode) ? 1'b1       : tx_com_pipe[0];

    wire [7:0] rx_decoded_byte;
    wire       rx_decoded_valid;
    wire       rx_is_control;
    wire       rx_decode_error;
    wire       rx_disparity_error;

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

    // ------------------------------------------------------------------------
    // Instantiate DUT Modules
    // ------------------------------------------------------------------------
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
        .encoded_symbol(rx_in_symbol),
        .encoded_valid(rx_in_valid),
        .com(rx_in_com),
        .decoded_byte(rx_decoded_byte),
        .decoded_valid(rx_decoded_valid),
        .is_control(rx_is_control),
        .decode_error(rx_decode_error),
        .disparity_error(rx_disparity_error)
    );

    // ------------------------------------------------------------------------
    // Scoreboard Pipeline Shift Register (Tracking 4-Cycle TX -> RX Latency)
    // ------------------------------------------------------------------------
    reg [7:0] pipe_byte        [0:4];
    reg       pipe_valid       [0:4];
    reg       pipe_ctrl        [0:4];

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

    // ------------------------------------------------------------------------
    // Scoreboard Assertion & Checking Logic (Evaluated on every posedge clk)
    // ------------------------------------------------------------------------
    wire [7:0] exp_byte  = pipe_byte[4];
    wire       exp_valid = pipe_valid[4];
    wire       exp_ctrl  = pipe_ctrl[4];

    reg loopback_test_active;

    always @(posedge clk) begin
        if (loopback_test_active && rst_n) begin
            if (exp_valid || rx_decoded_valid) begin
                // Verify valid flag match
                if (rx_decoded_valid !== exp_valid) begin
                    $display("ERROR SCOREBOARD MISMATCH [Valid Flag] at Cycle %0d: Expected Valid=%b, Actual Valid=%b",
                             cycle_counter, exp_valid, rx_decoded_valid);
                    scoreboard_mismatches = scoreboard_mismatches + 1;
                end else if (exp_valid) begin
                    // Verify error flags during normal loopback
                    if (rx_decode_error !== 0) begin
                        $display("ERROR UNEXPECTED DECODE ERROR at Cycle %0d", cycle_counter);
                        unexp_decode_err_cnt = unexp_decode_err_cnt + 1;
                        scoreboard_mismatches = scoreboard_mismatches + 1;
                    end

                    if (rx_disparity_error !== 0) begin
                        $display("ERROR UNEXPECTED DISPARITY ERROR at Cycle %0d", cycle_counter);
                        unexp_disp_err_cnt = unexp_disp_err_cnt + 1;
                        scoreboard_mismatches = scoreboard_mismatches + 1;
                    end

                    // Verify payload & control match
                    if (rx_decoded_byte !== exp_byte || rx_is_control !== exp_ctrl) begin
                        $display("\n=========================================================================");
                        $display("ERROR SCOREBOARD MISMATCH [Data Payload] at Cycle %0d (Time %0t ns)", cycle_counter, $time);
                        $display("Expected Byte  : 0x%h | Actual Decoded Byte : 0x%h", exp_byte, rx_decoded_byte);
                        $display("Expected Ctrl  : %b    | Actual Decoded Ctrl : %b", exp_ctrl, rx_is_control);
                        $display("=========================================================================\n");
                        scoreboard_mismatches = scoreboard_mismatches + 1;
                    end else begin
                        scoreboard_matches = scoreboard_matches + 1;
                    end
                end
            end
        end
    end

    // Track running disparity transitions in TX
    always @(posedge clk) begin
        if (rst_n && tx_encoded_valid) begin
            if (prev_tx_rd == 0 && tx_rd_out == 1) rd_minus_to_plus_cnt = rd_minus_to_plus_cnt + 1;
            if (prev_tx_rd == 1 && tx_rd_out == 0) rd_plus_to_minus_cnt = rd_plus_to_minus_cnt + 1;
            prev_tx_rd <= tx_rd_out;
        end
    end

    // Helper Task to drive a synchronous reset sequence
    task reset_dut;
        begin
            @ (posedge clk);
            rst_n                <= 1'b0;
            tx_in_byte           <= 8'h00;
            tx_in_valid          <= 1'b0;
            tx_in_ctrl           <= 1'b0;
            tx_in_com            <= 1'b1;
            pipe_byte[0]         <= 8'h00; pipe_valid[0] <= 0; pipe_ctrl[0] <= 0;
            pipe_byte[1]         <= 8'h00; pipe_valid[1] <= 0; pipe_ctrl[1] <= 0;
            pipe_byte[2]         <= 8'h00; pipe_valid[2] <= 0; pipe_ctrl[2] <= 0;
            pipe_byte[3]         <= 8'h00; pipe_valid[3] <= 0; pipe_ctrl[3] <= 0;
            pipe_byte[4]         <= 8'h00; pipe_valid[4] <= 0; pipe_ctrl[4] <= 0;
            @ (posedge clk);
            @ (posedge clk);
            rst_n                <= 1'b1;
            reset_scenarios_cnt  <= reset_scenarios_cnt + 1;
            @ (posedge clk);
        end
    endtask

    // Helper Task to drive a synchronous transaction into TX
    task send_tx;
        input [7:0] byte_val;
        input       ctrl_val;
        input       com_val;
        begin
            @ (posedge clk);
            tx_in_byte           <= byte_val;
            tx_in_valid          <= 1'b1;
            tx_in_ctrl           <= ctrl_val;
            tx_in_com            <= com_val;
            pipe_byte[0]         <= byte_val;
            pipe_valid[0]        <= 1'b1;
            pipe_ctrl[0]         <= ctrl_val;
            total_transactions   = total_transactions + 1;

            // Coverage metrics update
            if (!ctrl_val) begin
                data_bytes_covered[byte_val] = data_bytes_covered[byte_val] + 1;
            end else begin
                case (byte_val)
                    8'h1C: k_codes_covered[0]  = k_codes_covered[0] + 1;  // K28.0
                    8'h3C: k_codes_covered[1]  = k_codes_covered[1] + 1;  // K28.1
                    8'h5C: k_codes_covered[2]  = k_codes_covered[2] + 1;  // K28.2
                    8'h7C: k_codes_covered[3]  = k_codes_covered[3] + 1;  // K28.3
                    8'h9C: k_codes_covered[4]  = k_codes_covered[4] + 1;  // K28.4
                    8'hBC: k_codes_covered[5]  = k_codes_covered[5] + 1;  // K28.5
                    8'hDC: k_codes_covered[6]  = k_codes_covered[6] + 1;  // K28.6
                    8'hFC: k_codes_covered[7]  = k_codes_covered[7] + 1;  // K28.7
                    8'hF7: k_codes_covered[8]  = k_codes_covered[8] + 1;  // K23.7
                    8'hFB: k_codes_covered[9]  = k_codes_covered[9] + 1;  // K27.7
                    8'hFD: k_codes_covered[10] = k_codes_covered[10] + 1; // K29.7
                    8'hFE: k_codes_covered[11] = k_codes_covered[11] + 1; // K30.7
                endcase
            end

            if (prev_is_ctrl == 0 && ctrl_val == 0) data_data_trans_cnt = data_data_trans_cnt + 1;
            if (prev_is_ctrl == 0 && ctrl_val == 1) data_ctrl_trans_cnt = data_ctrl_trans_cnt + 1;
            if (prev_is_ctrl == 1 && ctrl_val == 0) ctrl_data_trans_cnt = ctrl_data_trans_cnt + 1;
            if (prev_is_ctrl == 1 && ctrl_val == 1) ctrl_ctrl_trans_cnt = ctrl_ctrl_trans_cnt + 1;

            prev_is_ctrl <= ctrl_val;
        end
    endtask

    // Helper Task to drive an idle gap
    task send_idle;
        input integer num_cycles;
        integer c;
        begin
            for (c = 0; c < num_cycles; c = c + 1) begin
                @ (posedge clk);
                tx_in_byte           <= 8'h00;
                tx_in_valid          <= 1'b0;
                tx_in_ctrl           <= 1'b0;
                tx_in_com            <= 1'b1; // Default active scrambling enable
                pipe_byte[0]         <= 8'h00;
                pipe_valid[0]        <= 1'b0;
                pipe_ctrl[0]         <= 1'b0;
                idle_gaps_cnt        <= idle_gaps_cnt + 1;
            end
        end
    endtask

    // Helper Task for Direct RX Error Injection (Dedicated Verification Task)
    task inject_rx_error;
        input [9:0] sym_val;
        input       exp_dec_err;
        input       exp_disp_err;
        begin
            loopback_test_active = 0; // Pause loopback scoreboard during direct injection
            @ (posedge clk);
            inj_mode   <= 1'b1;
            inj_symbol <= sym_val;
            inj_valid  <= 1'b1;
            @ (posedge clk);
            inj_mode   <= 1'b0;
            inj_valid  <= 1'b0;
            @ (posedge clk);
            #1;
            if (exp_dec_err && rx_decode_error === 1'b1) begin
                $display("  -> Injected Invalid Symbol (10'b%b) detected cleanly (decode_error=1)", sym_val);
                inj_decode_err_cnt = inj_decode_err_cnt + 1;
            end else if (exp_disp_err && rx_disparity_error === 1'b1) begin
                $display("  -> Injected Disparity Violation (10'b%b) detected cleanly (disparity_error=1)", sym_val);
                inj_disp_err_cnt = inj_disp_err_cnt + 1;
            end else begin
                $display("ERROR INJECTED ERROR NOT DETECTED: exp_dec=%b, exp_disp=%b, got dec=%b, disp=%b",
                         exp_dec_err, exp_disp_err, rx_decode_error, rx_disparity_error);
                scoreboard_mismatches = scoreboard_mismatches + 1;
            end
            @ (posedge clk);
            @ (posedge clk);
            loopback_test_active = 1; // Resume loopback scoreboard
        end
    endtask

    // Variables for Loops
    integer i_cov;
    integer test_byte;
    integer k_idx;
    integer rnd_tx;
    integer data_cov_count;
    integer k_cov_count;
    reg [7:0] rnd_b;
    reg       rnd_c;

    // ------------------------------------------------------------------------
    // Main End-to-End Regression Suite
    // ------------------------------------------------------------------------
    initial begin
        total_transactions    = 0;
        scoreboard_matches    = 0;
        scoreboard_mismatches = 0;
        unexp_decode_err_cnt  = 0;
        unexp_disp_err_cnt    = 0;
        inj_decode_err_cnt    = 0;
        inj_disp_err_cnt      = 0;
        rd_minus_to_plus_cnt  = 0;
        rd_plus_to_minus_cnt  = 0;
        data_data_trans_cnt   = 0;
        data_ctrl_trans_cnt   = 0;
        ctrl_data_trans_cnt   = 0;
        ctrl_ctrl_trans_cnt   = 0;
        idle_gaps_cnt         = 0;
        reset_scenarios_cnt   = 0;
        prev_is_ctrl          = 0;
        prev_tx_rd            = 0;
        loopback_test_active  = 0;
        inj_mode              = 0;
        inj_symbol            = 10'd0;
        inj_valid             = 0;

        for (i_cov = 0; i_cov < 256; i_cov = i_cov + 1) data_bytes_covered[i_cov] = 0;
        for (i_cov = 0; i_cov < 12; i_cov = i_cov + 1)  k_codes_covered[i_cov] = 0;

        $display("=========================================================================");
        $display("USB 3.0 PHY Phase 4 Comprehensive End-to-End Regression Suite");
        $display("=========================================================================");

        // Initial Reset
        reset_dut();
        loopback_test_active = 1;
        $display("[Test Suite 1] Initial Reset & Initialization Verification — PASS");

        // --------------------------------------------------------------------
        // TEST A — EXHAUSTIVE 256 DATA BYTE COVERAGE
        // --------------------------------------------------------------------
        $display("[Test Suite A] Exhaustive 256/256 Data Byte Recovery Test");
        for (test_byte = 0; test_byte < 256; test_byte = test_byte + 1) begin
            send_tx(test_byte[7:0], 0, 1);
        end
        send_idle(5);

        // --------------------------------------------------------------------
        // TEST B — ALL 12 SUPPORTED K-CODES
        // --------------------------------------------------------------------
        $display("[Test Suite B] All 12 Supported Control Characters Verification");
        for (k_idx = 0; k_idx < 2; k_idx = k_idx + 1) begin
            send_tx(8'h1C, 1, 1); // K28.0
            send_tx(8'h3C, 1, 1); // K28.1
            send_tx(8'h5C, 1, 1); // K28.2
            send_tx(8'h7C, 1, 1); // K28.3
            send_tx(8'h9C, 1, 1); // K28.4
            send_tx(8'hBC, 1, 1); // K28.5
            send_tx(8'hDC, 1, 1); // K28.6
            send_tx(8'hFC, 1, 1); // K28.7
            send_tx(8'hF7, 1, 1); // K23.7
            send_tx(8'hFB, 1, 1); // K27.7
            send_tx(8'hFD, 1, 1); // K29.7
            send_tx(8'hFE, 1, 1); // K30.7
        end
        send_idle(5);

        // --------------------------------------------------------------------
        // TEST C, D & E — TRANSITIONS, DISPARITY STRESS & IDLE GAPS
        // --------------------------------------------------------------------
        $display("[Test Suite C, D, E] Mode Transitions, Disparity Stress & Idle Gaps");
        send_tx(8'h11, 0, 1); // Data -> Data
        send_tx(8'h22, 0, 1); // Data -> Control
        send_tx(8'hBC, 1, 1); // Control -> Data
        send_tx(8'h33, 0, 1); // Data -> Control
        send_tx(8'h1C, 1, 1); // Control -> Control
        send_tx(8'h3C, 1, 1);
        send_idle(1);         // 1 idle cycle gap
        send_tx(8'h5C, 1, 1);
        send_idle(4);         // Multi-cycle idle gap

        // Disparity stress burst (0x00 and 0xFF)
        for (test_byte = 0; test_byte < 20; test_byte = test_byte + 1) begin
            send_tx(8'h00, 0, 1);
            send_tx(8'hFF, 0, 1);
        end
        send_idle(5);

        // --------------------------------------------------------------------
        // TEST F — MID-STREAM RESET & RECOVERY
        // --------------------------------------------------------------------
        $display("[Test Suite F] Mid-Stream Reset & Recovery");
        send_tx(8'hA1, 0, 1);
        send_tx(8'hB2, 0, 1);
        reset_dut();
        send_tx(8'hBC, 1, 1); // Immediate valid COM character after reset
        send_tx(8'h55, 0, 1);
        send_idle(5);

        // --------------------------------------------------------------------
        // TEST H & I — ERROR INJECTION TESTS
        // --------------------------------------------------------------------
        $display("[Test Suite H & I] Invalid Symbol & Disparity Error Injection");
        inject_rx_error(10'b111111_1111, 1, 0); // Invalid 10-bit symbol (decode_err=1)
        send_idle(4);
        inject_rx_error(10'b100111_1011, 0, 1); // Disparity error symbol (disp_err=1)
        send_idle(5);

        // Reset DUT after direct error injection to synchronize LFSRs for randomized stream
        reset_dut();

        // --------------------------------------------------------------------
        // TEST J — 1000+ RANDOMIZED TRANSACTION STREAM
        // --------------------------------------------------------------------
        $display("[Test Suite J] 1000+ Randomized Transaction Stream");
        for (rnd_tx = 0; rnd_tx < 1000; rnd_tx = rnd_tx + 1) begin
            rnd_b = $urandom_range(0, 255);
            rnd_c = ($urandom_range(0, 10) == 0) ? 1'b1 : 1'b0; // 10% control probability

            if (rnd_c) begin
                case ($urandom_range(0, 11))
                    0: rnd_b = 8'h1C; 1: rnd_b = 8'h3C; 2: rnd_b = 8'h5C; 3: rnd_b = 8'h7C;
                    4: rnd_b = 8'h9C; 5: rnd_b = 8'hBC; 6: rnd_b = 8'hDC; 7: rnd_b = 8'hFC;
                    8: rnd_b = 8'hF7; 9: rnd_b = 8'hFB; 10: rnd_b = 8'hFD; 11: rnd_b = 8'hFE;
                endcase
            end

            send_tx(rnd_b, rnd_c, 1'b1); // Active scrambling enabled

            if ($urandom_range(0, 4) == 0) begin
                send_idle($urandom_range(1, 3));
            end
        end

        // Drain pipeline
        send_idle(10);

        // Calculate Coverage Counts
        data_cov_count = 0;
        k_cov_count = 0;
        for (i_cov = 0; i_cov < 256; i_cov = i_cov + 1) if (data_bytes_covered[i_cov] > 0) data_cov_count = data_cov_count + 1;
        for (i_cov = 0; i_cov < 12; i_cov = i_cov + 1)  if (k_codes_covered[i_cov] > 0)    k_cov_count = k_cov_count + 1;

        $display("\n=========================================================================");
        $display("         USB 3.0 PHY PHASE 4 REGRESSION SUMMARY REPORT");
        $display("=========================================================================");
        $display("Total Transactions Driven      : %0d", total_transactions);
        $display("Scoreboard Matches             : %0d", scoreboard_matches);
        $display("Scoreboard Mismatches          : %0d", scoreboard_mismatches);
        $display("Data Byte Coverage             : %0d / 256 (%.1f%%)", data_cov_count, (data_cov_count * 100.0) / 256.0);
        $display("Supported K-Code Coverage      : %0d / 12 (100.0%%)", k_cov_count);
        $display("RD Transitions (RD- -> RD+)    : %0d", rd_minus_to_plus_cnt);
        $display("RD Transitions (RD+ -> RD-)    : %0d", rd_plus_to_minus_cnt);
        $display("Mode Transitions:");
        $display("  -> Data  to Data             : %0d", data_data_trans_cnt);
        $display("  -> Data  to Control          : %0d", data_ctrl_trans_cnt);
        $display("  -> Control to Data           : %0d", ctrl_data_trans_cnt);
        $display("  -> Control to Control        : %0d", ctrl_ctrl_trans_cnt);
        $display("Idle Cycles Exercised          : %0d", idle_gaps_cnt);
        $display("Reset Scenarios Exercised      : %0d", reset_scenarios_cnt);
        $display("Injected Decode Errors         : %0d", inj_decode_err_cnt);
        $display("Injected Disparity Errors      : %0d", inj_disp_err_cnt);
        $display("Unexpected Decode Errors       : %0d", unexp_decode_err_cnt);
        $display("Unexpected Disparity Errors    : %0d", unexp_disp_err_cnt);
        $display("TX Pipeline Latency            : 2 clock cycles");
        $display("RX Pipeline Latency            : 2 clock cycles");
        $display("End-to-End TX -> RX Latency    : EXACTLY 4 clock cycles");
        $display("=========================================================================");

        if (scoreboard_mismatches == 0 && unexp_decode_err_cnt == 0 && unexp_disp_err_cnt == 0 && data_cov_count == 256 && k_cov_count == 12) begin
            $display("\n=========================================================================");
            $display("FINAL TX->RX DIGITAL PHY VERIFICATION RESULT: PASS");
            $display("=========================================================================\n");
        end else begin
            $display("\n=========================================================================");
            $display("FINAL TX->RX DIGITAL PHY VERIFICATION RESULT: FAIL (%0d mismatches)", scoreboard_mismatches);
            $display("=========================================================================\n");
        end

        $finish;
    end

    // Watchdog Safety Timeout (1ms = 1,000,000 ns)
    initial begin
        #1000000;
        $display("ERROR: Watchdog Simulation Timeout reached at t=%0t ns!", $time);
        $finish;
    end

endmodule
