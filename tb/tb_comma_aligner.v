`timescale 1ns / 1ps

// ============================================================================
// Testbench: tb_comma_aligner
// Description: Verifies K28.5 comma detection and 10-bit barrel-shifter word
//              alignment across all 10 bit-slip offsets (0..9), idle gaps,
//              relock, and full end-to-end TX -> Bit-Slip Channel -> RX
//              recovery (phy_tx_top -> bit-slip channel -> phy_rx_top).
// ============================================================================

module tb_comma_aligner;

    reg        clk;
    reg        rst_n;
    reg        rx_rst_n;

    integer    errors;
    integer    off_idx;
    integer    idx;
    integer    rx_count;
    integer    slip_bits;

    reg  [7:0] exp_bytes [0:15];
    reg        exp_ctrls [0:15];
    reg  [9:0] ca_seq    [0:4];
    reg  [9:0] ca_prev;
    reg  [9:0] ca_curr;
    reg  [19:0] ca_comb;
    reg  [9:0] ca_word;
    integer    ca_out_idx;

    // ------------------------------------------------------------------------
    // Clock Generation (100 MHz)
    // ------------------------------------------------------------------------
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // ------------------------------------------------------------------------
    // Part A: Standalone comma_aligner DUT
    // ------------------------------------------------------------------------
    reg        ca_relock;
    reg        ca_in_valid;
    reg  [9:0] ca_in_symbol;
    wire [9:0] ca_aligned_symbol;
    wire       ca_aligned_valid;
    wire       ca_comma_locked;
    wire [3:0] ca_bit_offset;

    comma_aligner u_ca (
        .clk(clk),
        .rst_n(rst_n),
        .relock(ca_relock),
        .in_valid(ca_in_valid),
        .in_symbol(ca_in_symbol),
        .aligned_symbol(ca_aligned_symbol),
        .aligned_valid(ca_aligned_valid),
        .comma_locked(ca_comma_locked),
        .bit_offset(ca_bit_offset)
    );

    // ------------------------------------------------------------------------
    // Part B: Full TX -> Bit-Slip Channel -> phy_rx_top(ENABLE_COMMA_ALIGN=1)
    // ------------------------------------------------------------------------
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
        .clk(clk),
        .rst_n(rst_n),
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

    reg  [9:0]  slip_prev_sym;
    wire [19:0] slip_pair    = {slip_prev_sym, tx_enc_sym};
    wire [19:0] slip_shifted = slip_pair >> slip_bits;
    wire [9:0]  slipped_sym  = slip_shifted[9:0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            slip_prev_sym <= 10'b0101010101;
        else if (tx_enc_valid)
            slip_prev_sym <= tx_enc_sym;
    end

    wire [7:0] rx_decoded_byte;
    wire       rx_decoded_valid;
    wire       rx_is_control;
    wire       rx_decode_error;
    wire       rx_disparity_error;
    wire       rx_comma_locked;
    wire [3:0] rx_align_offset;

    phy_rx_top #(
        .ENABLE_COMMA_ALIGN(1)
    ) u_rx (
        .clk(clk),
        .rst_n(rx_rst_n),
        .encoded_symbol(slipped_sym),
        .encoded_valid(tx_enc_valid),
        .com(1'b1),
        .decoded_byte(rx_decoded_byte),
        .decoded_valid(rx_decoded_valid),
        .is_control(rx_is_control),
        .decode_error(rx_decode_error),
        .disparity_error(rx_disparity_error),
        .comma_locked(rx_comma_locked),
        .align_offset(rx_align_offset)
    );

    // Capture RX outputs during Part B
    always @(posedge clk) begin
        if (rx_rst_n && rx_decoded_valid) begin
            if (rx_decode_error || rx_disparity_error) begin
                $display("ERROR [Offset %0d, idx %0d] dec_err=%b disp_err=%b byte=0x%h",
                         slip_bits, rx_count, rx_decode_error, rx_disparity_error, rx_decoded_byte);
                errors = errors + 1;
            end
            if (rx_count < 14) begin
                if (rx_decoded_byte !== exp_bytes[rx_count] || rx_is_control !== exp_ctrls[rx_count]) begin
                    $display("ERROR [Offset %0d, idx %0d] exp=(0x%h, k=%b) got=(0x%h, k=%b)",
                             slip_bits, rx_count, exp_bytes[rx_count], exp_ctrls[rx_count],
                             rx_decoded_byte, rx_is_control);
                    errors = errors + 1;
                end
            end
            rx_count = rx_count + 1;
        end
    end

    task run_part_a_offset;
        input [3:0] off_val;
        integer k_i;
        begin
            @(posedge clk);
            ca_relock   <= 1'b1;
            ca_in_valid <= 1'b0;
            @(posedge clk);
            ca_relock   <= 1'b0;

            if (off_val[0] == 1'b0)
                ca_seq[0] = 10'b001111_1010; // K28.5 RD-
            else
                ca_seq[0] = 10'b110000_0101; // K28.5 RD+
            ca_seq[1] = 10'b100111_0100; // D0.0
            ca_seq[2] = 10'b011000_1011; // D0.0
            ca_seq[3] = 10'b101010_0101; // D21.2
            ca_seq[4] = 10'b010101_1010; // D10.5

            ca_prev    = 10'b101010_1010;
            ca_out_idx = 0;

            for (k_i = 0; k_i < 5; k_i = k_i + 1) begin
                ca_curr = ca_seq[k_i];
                ca_comb = {ca_prev, ca_curr};
                ca_comb = ca_comb >> off_val;
                ca_word = ca_comb[9:0];
                ca_prev = ca_curr;

                @(posedge clk);
                ca_in_valid  <= 1'b1;
                ca_in_symbol <= ca_word;
                #1;
                if (ca_aligned_valid) begin
                    if (ca_aligned_symbol !== ca_seq[ca_out_idx]) begin
                        $display("ERROR [Part A offset=%0d out=%0d] exp=%b got=%b",
                                 off_val, ca_out_idx, ca_seq[ca_out_idx], ca_aligned_symbol);
                        errors = errors + 1;
                    end
                    ca_out_idx = ca_out_idx + 1;
                end
            end

            // Flush final symbol with dummy trailing word
            ca_comb = {ca_prev, 10'b010101_0101};
            ca_comb = ca_comb >> off_val;
            ca_word = ca_comb[9:0];
            @(posedge clk);
            ca_in_valid  <= 1'b1;
            ca_in_symbol <= ca_word;
            #1;
            if (ca_aligned_valid) begin
                if (ca_aligned_symbol !== ca_seq[ca_out_idx]) begin
                    $display("ERROR [Part A offset=%0d out=%0d] exp=%b got=%b",
                             off_val, ca_out_idx, ca_seq[ca_out_idx], ca_aligned_symbol);
                    errors = errors + 1;
                end
                ca_out_idx = ca_out_idx + 1;
            end
            @(posedge clk);
            ca_in_valid  <= 1'b0;
            #1;
            if (ca_aligned_valid) begin
                if (ca_aligned_symbol !== ca_seq[ca_out_idx]) begin
                    $display("ERROR [Part A offset=%0d out=%0d] exp=%b got=%b",
                             off_val, ca_out_idx, ca_seq[ca_out_idx], ca_aligned_symbol);
                    errors = errors + 1;
                end
                ca_out_idx = ca_out_idx + 1;
            end
            if (!ca_comma_locked || ca_bit_offset !== off_val || ca_out_idx !== 5) begin
                $display("ERROR [Part A offset=%0d] lock=%b bit_offset=%0d out_cnt=%0d",
                         off_val, ca_comma_locked, ca_bit_offset, ca_out_idx);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        errors        = 0;
        rst_n         = 1'b0;
        rx_rst_n      = 1'b0;
        ca_relock     = 1'b0;
        ca_in_valid   = 1'b0;
        ca_in_symbol  = 10'd0;
        tx_data_in    = 8'h00;
        tx_data_valid = 1'b0;
        tx_is_control = 1'b0;
        tx_com        = 1'b1;
        slip_bits     = 0;
        rx_count      = 0;

        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // --------------------------------------------------------------------
        // PART A: Standalone comma_aligner across all 10 offsets & both K28.5
        // --------------------------------------------------------------------
        $display("[Comma Aligner TB] Part A: Standalone unit test (offsets 0..9, RD- & RD+)...");
        for (off_idx = 0; off_idx < 10; off_idx = off_idx + 1) begin
            run_part_a_offset(off_idx[3:0]);
        end

        // --------------------------------------------------------------------
        // PART B: Full TX -> Bit-Slip Channel -> RX across all 10 offsets
        // --------------------------------------------------------------------
        $display("[Comma Aligner TB] Part B: Full TX -> Bit-Slip -> RX recovery (offsets 0..9)...");
        for (off_idx = 0; off_idx < 10; off_idx = off_idx + 1) begin
            @(posedge clk);
            rst_n         <= 1'b0;
            rx_rst_n      <= 1'b0;
            tx_data_valid <= 1'b0;
            slip_bits      = off_idx;
            rx_count       = 0;
            repeat (3) @(posedge clk);
            rst_n    <= 1'b1;
            rx_rst_n <= 1'b1;
            @(posedge clk);

            exp_bytes[0]  = 8'hBC; exp_ctrls[0]  = 1'b1; // K28.5
            exp_bytes[1]  = 8'h11; exp_ctrls[1]  = 1'b0;
            exp_bytes[2]  = 8'h22; exp_ctrls[2]  = 1'b0;
            exp_bytes[3]  = 8'h33; exp_ctrls[3]  = 1'b0;
            exp_bytes[4]  = 8'h1C; exp_ctrls[4]  = 1'b1; // K28.0 (SKP)
            exp_bytes[5]  = 8'h44; exp_ctrls[5]  = 1'b0;
            exp_bytes[6]  = 8'h55; exp_ctrls[6]  = 1'b0;
            exp_bytes[7]  = 8'hAA; exp_ctrls[7]  = 1'b0;
            exp_bytes[8]  = 8'hFF; exp_ctrls[8]  = 1'b0;
            exp_bytes[9]  = 8'h00; exp_ctrls[9]  = 1'b0;
            exp_bytes[10] = 8'hF7; exp_ctrls[10] = 1'b1; // K23.7
            exp_bytes[11] = 8'h7E; exp_ctrls[11] = 1'b0;
            exp_bytes[12] = 8'h81; exp_ctrls[12] = 1'b0;
            exp_bytes[13] = 8'hBC; exp_ctrls[13] = 1'b1; // K28.5
            exp_bytes[14] = 8'h5C; exp_ctrls[14] = 1'b1; // Trailing flush symbol

            for (idx = 0; idx < 15; idx = idx + 1) begin
                @(posedge clk);
                tx_data_in    <= exp_bytes[idx];
                tx_is_control <= exp_ctrls[idx];
                tx_data_valid <= 1'b1;
                tx_com        <= 1'b1;
                if (idx == 6) begin
                    @(posedge clk);
                    tx_data_valid <= 1'b0;
                    repeat (3) @(posedge clk);
                end
            end

            @(posedge clk);
            tx_data_valid <= 1'b0;
            repeat (8) @(posedge clk);

            if (!rx_comma_locked || rx_align_offset !== slip_bits[3:0] || rx_count < 14) begin
                $display("ERROR [Part B offset=%0d] locked=%b align_off=%0d rx_count=%0d",
                         slip_bits, rx_comma_locked, rx_align_offset, rx_count);
                errors = errors + 1;
            end
        end

        $display("=========================================================================");
        $display("COMMA ALIGNER & BIT-SLIP RECOVERY SUMMARY: offsets=10/10, errors=%0d", errors);
        if (errors == 0)
            $display("FINAL COMMA ALIGNER VERIFICATION RESULT: PASS");
        else
            $display("FINAL COMMA ALIGNER VERIFICATION RESULT: FAIL");
        $display("=========================================================================");
        $finish;
    end

endmodule
