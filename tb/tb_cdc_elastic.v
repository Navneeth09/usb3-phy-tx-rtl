`timescale 1ns / 1ps

// ============================================================================
// Testbench: tb_cdc_elastic
// Description: Verifies Dual-Clock Async Gray-FIFO CDC + K28.5 Comma Aligner
//              + USB 3.0 SKP (K28.1) Elastic Compensation under +/-5000 ppm
//              clock drift and non-zero bit-slip offsets.
// ============================================================================

module tb_cdc_elastic;

    reg        rx_clk;
    reg        sys_clk;
    reg        rx_rst_n;
    reg        sys_rst_n;

    // Selectable clock periods (in ns, using real half-periods)
    real       rx_half_period;
    real       sys_half_period;

    initial begin
        rx_clk = 1'b0;
        forever #(rx_half_period) rx_clk = ~rx_clk;
    end

    initial begin
        sys_clk = 1'b0;
        forever #(sys_half_period) sys_clk = ~sys_clk;
    end

    // TX side runs in rx_clk domain (emulating recovered channel symbol clock)
    reg  [7:0] tx_data_in;
    reg        tx_data_valid;
    reg        tx_is_control;
    reg        tx_com;

    wire [7:0] tx_scr_byte;
    wire       tx_scr_valid;
    wire [9:0] tx_enc_sym;
    wire       tx_enc_valid;
    wire       tx_rd_out;
    wire       tx_inv_k;

    phy_tx_top u_tx (
        .clk(rx_clk),
        .rst_n(rx_rst_n),
        .data_in(tx_data_in),
        .data_valid(tx_data_valid),
        .is_control(tx_is_control),
        .com(tx_com),
        .scrambled_byte(tx_scr_byte),
        .scrambled_valid(tx_scr_valid),
        .encoded_symbol(tx_enc_sym),
        .encoded_valid(tx_enc_valid),
        .rd_out(tx_rd_out),
        .invalid_k_err(tx_inv_k)
    );

    // Bit-slip channel model
    integer    slip_bits;
    reg  [9:0] slip_prev_sym;
    wire [19:0] slip_pair    = {slip_prev_sym, tx_enc_sym};
    wire [19:0] slip_shifted = slip_pair >> slip_bits;
    wire [9:0]  slipped_sym  = slip_shifted[9:0];

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n)
            slip_prev_sym <= 10'b0101010101;
        else if (tx_enc_valid)
            slip_prev_sym <= tx_enc_sym;
    end

    // Dual-clock RX CDC DUT
    wire [7:0] rx_decoded_byte;
    wire       rx_decoded_valid;
    wire       rx_is_control;
    wire       rx_decode_error;
    wire       rx_disparity_error;
    wire       rx_comma_locked;
    wire [3:0] rx_align_offset;
    wire       rx_skp_dropped;
    wire       rx_elastic_hold;
    wire       rx_fifo_overflow;
    wire       rx_fifo_underflow;

    phy_rx_cdc_top #(
        .ENABLE_COMMA_ALIGN(1)
    ) u_rx_cdc (
        .rx_clk(rx_clk),
        .rx_rst_n(rx_rst_n),
        .relock(1'b0),
        .encoded_symbol(slipped_sym),
        .encoded_valid(tx_enc_valid),
        .com(1'b1),
        .sys_clk(sys_clk),
        .sys_rst_n(sys_rst_n),
        .decoded_byte(rx_decoded_byte),
        .decoded_valid(rx_decoded_valid),
        .is_control(rx_is_control),
        .decode_error(rx_decode_error),
        .disparity_error(rx_disparity_error),
        .comma_locked(rx_comma_locked),
        .align_offset(rx_align_offset),
        .skp_dropped(rx_skp_dropped),
        .elastic_hold(rx_elastic_hold),
        .fifo_overflow(rx_fifo_overflow),
        .fifo_underflow(rx_fifo_underflow)
    );

    // Scoreboard queue for expected non-SKP payload/control symbols
    localparam integer MAX_Q = 1024;
    reg [7:0] exp_q_byte [0:MAX_Q-1];
    reg       exp_q_ctrl [0:MAX_Q-1];
    integer   exp_wr_idx;
    integer   exp_rd_idx;

    integer   errors;
    integer   skp_drop_cnt;
    integer   elastic_hold_cnt;
    integer   matched_payloads;
    integer   skp_received_cnt;
    integer   active_check;

    // Count rx_clk-domain events
    always @(posedge rx_clk) begin
        if (rx_rst_n && active_check) begin
            if (rx_skp_dropped)
                skp_drop_cnt = skp_drop_cnt + 1;
            if (rx_fifo_overflow) begin
                $display("ERROR: Elastic FIFO overflow at t=%0t", $time);
                errors = errors + 1;
            end
        end
    end

    // Count sys_clk-domain events & verify recovered payload stream
    always @(posedge sys_clk) begin
        if (sys_rst_n && active_check) begin
            if (rx_elastic_hold)
                elastic_hold_cnt = elastic_hold_cnt + 1;
            if (rx_fifo_underflow) begin
                $display("ERROR: Elastic FIFO underflow at t=%0t", $time);
                errors = errors + 1;
            end
            if (rx_decoded_valid) begin
                if (rx_decode_error || rx_disparity_error) begin
                    $display("ERROR: RX error dec=%b disp=%b byte=0x%h at t=%0t",
                             rx_decode_error, rx_disparity_error, rx_decoded_byte, $time);
                    errors = errors + 1;
                end
                // Skip SKP (K28.1 = 8'h3C, ctrl=1) when comparing payload queue
                // because SKP pairs may be dropped by the elastic buffer
                if (rx_is_control && rx_decoded_byte == 8'h3C) begin
                    skp_received_cnt = skp_received_cnt + 1;
                end else begin
                    if (exp_rd_idx >= exp_wr_idx) begin
                        $display("ERROR: Unexpected extra output byte=0x%h ctrl=%b at t=%0t",
                                 rx_decoded_byte, rx_is_control, $time);
                        errors = errors + 1;
                    end else begin
                        if (rx_decoded_byte !== exp_q_byte[exp_rd_idx] ||
                            rx_is_control !== exp_q_ctrl[exp_rd_idx]) begin
                            $display("ERROR [Payload #%0d] exp=(0x%h, k=%b) got=(0x%h, k=%b) at t=%0t",
                                     exp_rd_idx, exp_q_byte[exp_rd_idx], exp_q_ctrl[exp_rd_idx],
                                     rx_decoded_byte, rx_is_control, $time);
                            errors = errors + 1;
                        end else begin
                            matched_payloads = matched_payloads + 1;
                        end
                        exp_rd_idx = exp_rd_idx + 1;
                    end
                end
            end
        end
    end

    task send_symbol;
        input [7:0] b;
        input       is_k;
        input       record_in_q;
        begin
            @(posedge rx_clk);
            tx_data_in    <= b;
            tx_is_control <= is_k;
            tx_data_valid <= 1'b1;
            tx_com        <= 1'b1;
            if (record_in_q) begin
                exp_q_byte[exp_wr_idx] = b;
                exp_q_ctrl[exp_wr_idx] = is_k;
                exp_wr_idx = exp_wr_idx + 1;
            end
        end
    endtask

    task run_drift_scenario;
        input real    rx_hp;
        input real    sys_hp;
        input integer slip_val;
        input integer num_frames;
        input integer expect_skp_drop;
        input integer expect_hold;
        integer f, j;
        reg [7:0] dval;
        begin
            active_check     = 0;
            rx_half_period   = rx_hp;
            sys_half_period  = sys_hp;
            slip_bits        = slip_val;
            exp_wr_idx       = 0;
            exp_rd_idx       = 0;
            skp_drop_cnt     = 0;
            elastic_hold_cnt = 0;
            matched_payloads = 0;
            skp_received_cnt = 0;

            rx_rst_n      = 1'b0;
            sys_rst_n     = 1'b0;
            tx_data_valid = 1'b0;
            tx_data_in    = 8'h00;
            tx_is_control = 1'b0;
            tx_com        = 1'b1;

            repeat (5) @(posedge rx_clk);
            repeat (5) @(posedge sys_clk);
            rx_rst_n     = 1'b1;
            sys_rst_n    = 1'b1;
            active_check = 1;
            @(posedge rx_clk);

            // Start link with K28.5 comma so aligner locks on slip_val
            send_symbol(8'hBC, 1'b1, 1'b1);

            for (f = 0; f < num_frames; f = f + 1) begin
                // Send 8 scrambled payload bytes
                for (j = 0; j < 8; j = j + 1) begin
                    dval = ((f * 8 + j) * 7 + 8'h15) & 8'hFF;
                    send_symbol(dval, 1'b0, 1'b1);
                end
                // Send USB 3.0 SKP Ordered Set pair (K28.1, K28.1) - RD-preserving!
                send_symbol(8'h3C, 1'b1, 1'b0);
                send_symbol(8'h3C, 1'b1, 1'b0);
            end

            // Send trailing K28.5 dummy symbols to flush comma aligner & FIFO cushion
            for (j = 0; j < 10; j = j + 1) begin
                send_symbol(8'h3C, 1'b1, 1'b0);
            end

            @(posedge rx_clk);
            tx_data_valid <= 1'b0;
            repeat (25) @(posedge sys_clk);

            if (!rx_comma_locked || rx_align_offset !== slip_val[3:0]) begin
                $display("ERROR: Comma aligner failed! locked=%b offset=%0d (exp %0d)",
                         rx_comma_locked, rx_align_offset, slip_val);
                errors = errors + 1;
            end
            if (matched_payloads !== exp_wr_idx) begin
                $display("ERROR: Payload mismatch count! matched=%0d expected=%0d",
                         matched_payloads, exp_wr_idx);
                errors = errors + 1;
            end
            if (expect_skp_drop && skp_drop_cnt == 0) begin
                $display("ERROR: Expected SKP drops when rx_clk faster than sys_clk, got 0!");
                errors = errors + 1;
            end
            if (expect_hold && elastic_hold_cnt == 0) begin
                $display("ERROR: Expected elastic holds when sys_clk faster than rx_clk, got 0!");
                errors = errors + 1;
            end

            $display("  -> Scenario (rx_hp=%.3f ns, sys_hp=%.3f ns, slip=%0d): payloads=%0d/%0d, skp_rx=%0d, skp_drop=%0d, elastic_hold=%0d",
                     rx_hp, sys_hp, slip_val, matched_payloads, exp_wr_idx, skp_received_cnt, skp_drop_cnt, elastic_hold_cnt);
        end
    endtask

    initial begin
        errors          = 0;
        rx_half_period  = 5.0;
        sys_half_period = 5.0;

        $display("=========================================================================");
        $display("USB 3.0 PHY Dual-Clock CDC & Elastic Buffer Verification Suite");
        $display("=========================================================================");

        // Scenario 1: rx_clk FASTER than sys_clk (~+20,000 ppm stress: 4.90ns vs 5.00ns)
        // Forces FIFO fill up to WATERMARK_HIGH and triggers SKP pair dropping
        $display("[CDC Test 1] rx_clk faster than sys_clk (slip=3, SKP drop stress)...");
        run_drift_scenario(4.90, 5.00, 3, 45, 1, 0);

        // Scenario 2: sys_clk FASTER than rx_clk (~-20,000 ppm stress: 5.00ns vs 4.90ns)
        // Forces FIFO fill down to WATERMARK_LOW and triggers elastic hold/refill
        $display("[CDC Test 2] sys_clk faster than rx_clk (slip=7, elastic hold stress)...");
        run_drift_scenario(5.00, 4.90, 7, 45, 0, 1);

        // Scenario 3: Realistic USB 3.0 +/-300 ppm drift (4.9985ns vs 5.000ns)
        $display("[CDC Test 3] Realistic USB 3.0 +300 ppm clock drift (slip=5)...");
        run_drift_scenario(4.9985, 5.000, 5, 40, 0, 0);

        $display("=========================================================================");
        $display("CDC & ELASTIC BUFFER VERIFICATION SUMMARY: errors=%0d", errors);
        if (errors == 0)
            $display("FINAL CDC & ELASTIC BUFFER VERIFICATION RESULT: PASS");
        else
            $display("FINAL CDC & ELASTIC BUFFER VERIFICATION RESULT: FAIL");
        $display("=========================================================================");
        $finish;
    end

endmodule
