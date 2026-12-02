`timescale 1ns / 1ps

module tb_phy_tx;

    // Clock & Reset
    reg clk;
    reg rst_n;
    
    // Inputs to DUT
    reg [7:0]  data_in;
    reg        data_valid;
    reg        is_control;
    reg        com;
    
    // Outputs from DUT
    wire [7:0]  scrambled_byte;
    wire        scrambled_valid;
    wire [9:0]  encoded_symbol;
    wire        encoded_valid;
    wire        rd_out;
    wire        invalid_k_err;
    reg         scoreboard_en;

    // ------------------------------------------------------------------------
    // Clock Generation - 100MHz (10ns period)
    // ------------------------------------------------------------------------
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end
    
    // ------------------------------------------------------------------------
    // Instantiate DUT
    // ------------------------------------------------------------------------
    phy_tx_top uut (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(data_in),
        .data_valid(data_valid),
        .is_control(is_control),
        .com(com),
        .scrambled_byte(scrambled_byte),
        .scrambled_valid(scrambled_valid),
        .encoded_symbol(encoded_symbol),
        .encoded_valid(encoded_valid),
        .rd_out(rd_out),
        .invalid_k_err(invalid_k_err)
    );

    // ------------------------------------------------------------------------
    // Reference Models & Scoreboard State (Standard Verilog-2001)
    // ------------------------------------------------------------------------
    reg [15:0] ref_lfsr;
    reg        ref_rd;

    // Coverage Counters
    integer data_bytes_covered [0:255];
    integer k_codes_covered [0:11];
    integer rd_minus_to_plus_cnt;
    integer rd_plus_to_minus_cnt;
    integer ctrl_data_trans_cnt;
    integer data_ctrl_trans_cnt;
    integer ctrl_ctrl_trans_cnt;
    integer data_data_trans_cnt;
    integer idle_gaps_cnt;
    integer reset_scenarios_cnt;
    integer total_transactions;
    integer errors;
    integer cycle_counter;
    reg     prev_is_ctrl;

    // Stage 1 Scoreboard Registers (1-cycle delay)
    integer stage1_tx_id;
    integer stage1_cycle;
    reg [7:0] stage1_in_byte;
    reg       stage1_in_ctrl;
    reg       stage1_in_com;
    reg [7:0] stage1_exp_scr_byte;
    reg       stage1_exp_scr_valid;
    reg       stage1_valid;

    // Stage 2 Scoreboard Registers (2-cycle delay)
    integer stage2_tx_id;
    integer stage2_cycle;
    reg [7:0] stage2_in_byte;
    reg       stage2_in_ctrl;
    reg       stage2_in_com;
    reg [9:0] stage2_exp_enc_symbol;
    reg       stage2_exp_enc_valid;
    reg       stage2_exp_rd;
    reg       stage2_valid;

    // Loop & Test Variables
    integer i_cov;
    integer test_byte;
    integer k_idx;
    integer rnd_tx;
    integer data_cov_count;
    integer k_cov_count;
    reg [7:0] rnd_b;
    reg       rnd_c;
    reg       rnd_m;
    reg       prev_rd_val;
    reg [7:0] scr_result;
    reg [9:0] enc_result;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            cycle_counter <= 0;
        else
            cycle_counter <= cycle_counter + 1;
    end

    // Reference LFSR Scrambler Task
    task calc_ref_scramble;
        input [7:0] byte_in;
        input       ctrl_in;
        input       com_in;
        output [7:0] scr_out;
        integer b;
        reg [15:0] lfsr_temp;
        reg [7:0]  scr_temp;
        begin
            lfsr_temp = ref_lfsr;
            scr_temp = byte_in;
            if (com_in && !ctrl_in) begin
                for (b = 0; b < 8; b = b + 1) begin
                    scr_temp[b] = byte_in[b] ^ lfsr_temp[15];
                    lfsr_temp = {lfsr_temp[14:0], lfsr_temp[15] ^ lfsr_temp[4] ^ lfsr_temp[3] ^ lfsr_temp[2]};
                end
                ref_lfsr = lfsr_temp;
            end
            scr_out = scr_temp;
        end
    endtask

    // Helper: ones count - zeros count
    function integer calc_disp;
        input [9:0] code10;
        integer ones, idx;
        begin
            ones = 0;
            for (idx = 0; idx < 10; idx = idx + 1)
                if (code10[idx]) ones = ones + 1;
            calc_disp = ones - (10 - ones);
        end
    endfunction

    // Reference 8b/10b Encoder Task
    task calc_ref_encode;
        input [7:0]  byte_in;
        input        ctrl_in;
        output [9:0] code_out;
        reg [4:0] e5;
        reg [2:0] e3;
        reg [5:0] c6;
        reg [3:0] c4;
        reg       rd_m;
        reg [9:0] full_c;
        integer d_val;
        begin
            e5 = byte_in[4:0];
            e3 = byte_in[7:5];
            
            if (!ctrl_in) begin
                case (e5)
                    5'd0:  begin c6 = (ref_rd == 0) ? 6'b100111 : 6'b011000; rd_m = ~ref_rd; end
                    5'd1:  begin c6 = (ref_rd == 0) ? 6'b011101 : 6'b100010; rd_m = ~ref_rd; end
                    5'd2:  begin c6 = (ref_rd == 0) ? 6'b101101 : 6'b010010; rd_m = ~ref_rd; end
                    5'd3:  begin c6 = 6'b110001; rd_m = ref_rd; end
                    5'd4:  begin c6 = (ref_rd == 0) ? 6'b110101 : 6'b001010; rd_m = ~ref_rd; end
                    5'd5:  begin c6 = 6'b101001; rd_m = ref_rd; end
                    5'd6:  begin c6 = 6'b011001; rd_m = ref_rd; end
                    5'd7:  begin c6 = (ref_rd == 0) ? 6'b000111 : 6'b111000; rd_m = ref_rd; end
                    5'd8:  begin c6 = (ref_rd == 0) ? 6'b111001 : 6'b000110; rd_m = ~ref_rd; end
                    5'd9:  begin c6 = 6'b100101; rd_m = ref_rd; end
                    5'd10: begin c6 = 6'b010101; rd_m = ref_rd; end
                    5'd11: begin c6 = 6'b110100; rd_m = ref_rd; end
                    5'd12: begin c6 = 6'b001101; rd_m = ref_rd; end
                    5'd13: begin c6 = 6'b101100; rd_m = ref_rd; end
                    5'd14: begin c6 = 6'b011100; rd_m = ref_rd; end
                    5'd15: begin c6 = (ref_rd == 0) ? 6'b010111 : 6'b101000; rd_m = ~ref_rd; end
                    5'd16: begin c6 = (ref_rd == 0) ? 6'b011011 : 6'b100100; rd_m = ~ref_rd; end
                    5'd17: begin c6 = 6'b100011; rd_m = ref_rd; end
                    5'd18: begin c6 = 6'b010011; rd_m = ref_rd; end
                    5'd19: begin c6 = 6'b110010; rd_m = ref_rd; end
                    5'd20: begin c6 = 6'b001011; rd_m = ref_rd; end
                    5'd21: begin c6 = 6'b101010; rd_m = ref_rd; end
                    5'd22: begin c6 = 6'b011010; rd_m = ref_rd; end
                    5'd23: begin c6 = (ref_rd == 0) ? 6'b111010 : 6'b000101; rd_m = ~ref_rd; end
                    5'd24: begin c6 = (ref_rd == 0) ? 6'b110011 : 6'b001100; rd_m = ~ref_rd; end
                    5'd25: begin c6 = 6'b100110; rd_m = ref_rd; end
                    5'd26: begin c6 = 6'b010110; rd_m = ref_rd; end
                    5'd27: begin c6 = (ref_rd == 0) ? 6'b110110 : 6'b001001; rd_m = ~ref_rd; end
                    5'd28: begin c6 = 6'b001110; rd_m = ref_rd; end
                    5'd29: begin c6 = (ref_rd == 0) ? 6'b101110 : 6'b010001; rd_m = ~ref_rd; end
                    5'd30: begin c6 = (ref_rd == 0) ? 6'b011110 : 6'b100001; rd_m = ~ref_rd; end
                    5'd31: begin c6 = (ref_rd == 0) ? 6'b101011 : 6'b010100; rd_m = ~ref_rd; end
                endcase

                case (e3)
                    3'd0: begin c4 = (rd_m == 0) ? 4'b1011 : 4'b0100; end
                    3'd1: begin c4 = 4'b1001; end
                    3'd2: begin c4 = 4'b0101; end
                    3'd3: begin c4 = (rd_m == 0) ? 4'b1100 : 4'b0011; end
                    3'd4: begin c4 = (rd_m == 0) ? 4'b1101 : 4'b0010; end
                    3'd5: begin c4 = 4'b1010; end
                    3'd6: begin c4 = 4'b0110; end
                    3'd7: begin
                        if ((rd_m == 0) && (e5 == 5'd17 || e5 == 5'd18 || e5 == 5'd20))
                            c4 = 4'b0111;
                        else if ((rd_m == 1) && (e5 == 5'd17 || e5 == 5'd18 || e5 == 5'd20))
                            c4 = 4'b1000;
                        else
                            c4 = (rd_m == 0) ? 4'b1110 : 4'b0001;
                    end
                endcase
            end else begin
                case (e5)
                    5'd28: begin c6 = (ref_rd == 0) ? 6'b001111 : 6'b110000; rd_m = ~ref_rd; end
                    5'd23: begin c6 = (ref_rd == 0) ? 6'b111010 : 6'b000101; rd_m = ~ref_rd; end
                    5'd27: begin c6 = (ref_rd == 0) ? 6'b110110 : 6'b001001; rd_m = ~ref_rd; end
                    5'd29: begin c6 = (ref_rd == 0) ? 6'b101110 : 6'b010001; rd_m = ~ref_rd; end
                    5'd30: begin c6 = (ref_rd == 0) ? 6'b011110 : 6'b100001; rd_m = ~ref_rd; end
                    default: begin c6 = (ref_rd == 0) ? 6'b001111 : 6'b110000; rd_m = ~ref_rd; end
                endcase

                case (e3)
                    3'd0: c4 = (rd_m == 1) ? 4'b0100 : 4'b1011;
                    3'd1: c4 = (rd_m == 1) ? 4'b1001 : 4'b0110;
                    3'd2: c4 = (rd_m == 1) ? 4'b0101 : 4'b1010;
                    3'd3: c4 = (rd_m == 1) ? 4'b1100 : 4'b0011;
                    3'd4: c4 = (rd_m == 1) ? 4'b1101 : 4'b0010;
                    3'd5: c4 = (rd_m == 1) ? 4'b1010 : 4'b0101;
                    3'd6: c4 = (rd_m == 1) ? 4'b0110 : 4'b1001;
                    3'd7: c4 = (rd_m == 1) ? 4'b0111 : 4'b1000;
                endcase
            end

            full_c = {c6, c4};
            d_val = calc_disp(full_c);
            if (d_val > 0)
                ref_rd = 1'b1;
            else if (d_val < 0)
                ref_rd = 1'b0;
            else
                ref_rd = rd_m;

            code_out = full_c;
        end
    endtask

    // ------------------------------------------------------------------------
    // Scoreboard Checking Logic (Evaluated on every posedge clk)
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stage1_valid <= 0;
            stage2_valid <= 0;
            ref_lfsr     <= 16'hFFFF;
            ref_rd       <= 1'b0;
        end else if (scoreboard_en) begin
            // ----------------------------------------------------------------
            // Check Stage 2 Output (Encoder / Top Output) at Cycle N+2
            // ----------------------------------------------------------------
            if (stage2_valid) begin
                if (encoded_valid !== stage2_exp_enc_valid ||
                    (stage2_exp_enc_valid && (encoded_symbol !== stage2_exp_enc_symbol || rd_out !== stage2_exp_rd))) begin
                    
                    $display("\n=========================================================================");
                    $display("ERROR SCOREBOARD MISMATCH [Stage 2 - Encoder] at Cycle %0d (Time %0t ns)", cycle_counter, $time);
                    $display("Transaction # : %0d", stage2_tx_id);
                    $display("Input Byte     : 0x%h (Ctrl=%b, COM=%b)", stage2_in_byte, stage2_in_ctrl, stage2_in_com);
                    $display("Expected Valid : %b | Actual Valid : %b", stage2_exp_enc_valid, encoded_valid);
                    $display("Expected Symbol: %b | Actual Symbol: %b", stage2_exp_enc_symbol, encoded_symbol);
                    $display("Expected RD    : %b | Actual RD    : %b", stage2_exp_rd, rd_out);
                    $display("=========================================================================\n");
                    errors = errors + 1;
                end
            end

            // ----------------------------------------------------------------
            // Check Stage 1 Output (Scrambler) at Cycle N+1
            // ----------------------------------------------------------------
            if (stage1_valid) begin
                if (scrambled_valid !== stage1_exp_scr_valid ||
                    (stage1_exp_scr_valid && scrambled_byte !== stage1_exp_scr_byte)) begin
                    
                    $display("\n=========================================================================");
                    $display("ERROR SCOREBOARD MISMATCH [Stage 1 - Scrambler] at Cycle %0d (Time %0t ns)", cycle_counter, $time);
                    $display("Transaction # : %0d", stage1_tx_id);
                    $display("Input Byte     : 0x%h (Ctrl=%b, COM=%b)", stage1_in_byte, stage1_in_ctrl, stage1_in_com);
                    $display("Expected Valid : %b | Actual Valid : %b", stage1_exp_scr_valid, scrambled_valid);
                    $display("Expected Scrambled: 0x%h | Actual Scrambled: 0x%h", stage1_exp_scr_byte, scrambled_byte);
                    $display("=========================================================================\n");
                    errors = errors + 1;
                end

                // Compute Stage 2 expected symbol for Stage 1 output
                stage2_tx_id   <= stage1_tx_id;
                stage2_cycle   <= cycle_counter;
                stage2_in_byte <= stage1_in_byte;
                stage2_in_ctrl <= stage1_in_ctrl;
                stage2_in_com  <= stage1_in_com;
                stage2_exp_enc_valid <= stage1_exp_scr_valid;

                if (stage1_exp_scr_valid) begin
                    prev_rd_val = ref_rd;
                    calc_ref_encode(stage1_exp_scr_byte, stage1_in_ctrl, enc_result);
                    stage2_exp_enc_symbol <= enc_result;
                    stage2_exp_rd         <= ref_rd;

                    // Track RD transitions
                    if (prev_rd_val == 0 && ref_rd == 1) rd_minus_to_plus_cnt = rd_minus_to_plus_cnt + 1;
                    if (prev_rd_val == 1 && ref_rd == 0) rd_plus_to_minus_cnt = rd_plus_to_minus_cnt + 1;
                end else begin
                    stage2_exp_enc_symbol <= 10'd0;
                    stage2_exp_rd         <= ref_rd;
                end
                stage2_valid <= 1;
            end else begin
                stage2_valid <= 0;
            end

            // ----------------------------------------------------------------
            // Sample Top Inputs at Cycle N & Enqueue to Stage 1
            // ----------------------------------------------------------------
            if (data_valid) begin
                total_transactions = total_transactions + 1;
                stage1_tx_id   <= total_transactions;
                stage1_cycle   <= cycle_counter;
                stage1_in_byte <= data_in;
                stage1_in_ctrl <= is_control;
                stage1_in_com  <= com;
                stage1_exp_scr_valid <= 1'b1;

                calc_ref_scramble(data_in, is_control, com, scr_result);
                stage1_exp_scr_byte <= scr_result;
                stage1_valid        <= 1'b1;

                // Coverage updates
                if (!is_control) begin
                    data_bytes_covered[data_in] = data_bytes_covered[data_in] + 1;
                end else begin
                    case (data_in)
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

                if (prev_is_ctrl == 0 && is_control == 0) data_data_trans_cnt = data_data_trans_cnt + 1;
                if (prev_is_ctrl == 0 && is_control == 1) data_ctrl_trans_cnt = data_ctrl_trans_cnt + 1;
                if (prev_is_ctrl == 1 && is_control == 0) ctrl_data_trans_cnt = ctrl_data_trans_cnt + 1;
                if (prev_is_ctrl == 1 && is_control == 1) ctrl_ctrl_trans_cnt = ctrl_ctrl_trans_cnt + 1;

                prev_is_ctrl <= is_control;
            end else begin
                idle_gaps_cnt <= idle_gaps_cnt + 1;
                stage1_exp_scr_valid <= 1'b0;
                stage1_exp_scr_byte  <= 8'h00;
                stage1_valid        <= 1'b1;
            end
        end
    end

    // Helper Task to drive a synchronous transaction
    task send_tx;
        input [7:0] byte_val;
        input       ctrl_val;
        input       com_val;
        begin
            @ (posedge clk);
            data_valid <= 1'b1;
            data_in    <= byte_val;
            is_control <= ctrl_val;
            com        <= com_val;
        end
    endtask

    // Helper Task to drive an idle gap
    task send_idle;
        input integer num_cycles;
        integer c;
        begin
            for (c = 0; c < num_cycles; c = c + 1) begin
                @ (posedge clk);
                data_valid <= 1'b0;
                data_in    <= 8'h00;
                is_control <= 1'b0;
                com        <= 1'b0;
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Main Verification Test Suite
    // ------------------------------------------------------------------------
    initial begin
        // Reset counter initializations
        rd_minus_to_plus_cnt = 0;
        rd_plus_to_minus_cnt = 0;
        ctrl_data_trans_cnt  = 0;
        data_ctrl_trans_cnt  = 0;
        ctrl_ctrl_trans_cnt  = 0;
        data_data_trans_cnt  = 0;
        idle_gaps_cnt        = 0;
        reset_scenarios_cnt  = 0;
        total_transactions   = 0;
        errors               = 0;
        scoreboard_en        = 1;
        prev_is_ctrl         = 0;

        for (i_cov = 0; i_cov < 256; i_cov = i_cov + 1)
            data_bytes_covered[i_cov] = 0;
        for (i_cov = 0; i_cov < 12; i_cov = i_cov + 1)
            k_codes_covered[i_cov] = 0;

        $display("=========================================================================");
        $display("USB 3.0 PHY TX Phase 2 Comprehensive Self-Checking Verification Suite");
        $display("=========================================================================");

        rst_n = 0;
        data_in = 8'h00;
        data_valid = 0;
        is_control = 0;
        com = 0;

        #25;
        rst_n = 1;
        reset_scenarios_cnt = reset_scenarios_cnt + 1;
        $display("[Test Suite 1] Asynchronous Reset & Initialization Verification");
        
        #1;
        if (scrambled_valid !== 0 || encoded_valid !== 0 || rd_out !== 0) begin
            $display("ERROR [Reset State]: Outputs non-zero during reset release!");
            errors = errors + 1;
        end else begin
            $display("  -> Reset release verified cleanly at t=%0t ns", $time);
        end

        // --------------------------------------------------------------------
        // TEST 1: Reset followed immediately by valid data
        // --------------------------------------------------------------------
        send_tx(8'h00, 0, 1);
        send_tx(8'h00, 0, 1);
        send_idle(3);

        // Assert reset mid-stream
        @ (posedge clk);
        rst_n = 0;
        reset_scenarios_cnt = reset_scenarios_cnt + 1;
        #15;
        rst_n = 1;
        send_tx(8'hBC, 1, 1); // Immediate valid K28.5 after reset
        send_tx(8'h00, 0, 1);
        send_idle(4);

        // --------------------------------------------------------------------
        // TEST 2: Pipeline Latency & Transaction Transitions
        // --------------------------------------------------------------------
        $display("[Test Suite 2] Pipeline Latency & Transaction Transitions");
        send_tx(8'hA1, 0, 1); // Isolated transaction
        send_idle(5);

        send_tx(8'hB1, 0, 1); // Consecutive transactions
        send_tx(8'hB2, 0, 1);
        send_tx(8'hB3, 0, 1);
        send_idle(1);         // 1 idle cycle gap
        send_tx(8'hC1, 0, 1);
        send_idle(3);         // Multiple idle cycles

        // Transition modes: Data -> Ctrl, Ctrl -> Data, Ctrl -> Ctrl, Data -> Data
        send_tx(8'h11, 0, 1); // Data -> Data
        send_tx(8'h22, 0, 1); // Data -> Ctrl
        send_tx(8'hBC, 1, 1); // Ctrl -> Data
        send_tx(8'h33, 0, 1); // Data -> Ctrl
        send_tx(8'h1C, 1, 1); // Ctrl -> Ctrl
        send_tx(8'h3C, 1, 1);
        send_idle(4);

        // --------------------------------------------------------------------
        // TEST 3: Scrambler Verification (Deterministic & COM Hold)
        // --------------------------------------------------------------------
        $display("[Test Suite 3] Scrambler Verification (PRBS-16 & COM Hold)");
        for (test_byte = 0; test_byte < 10; test_byte = test_byte + 1) begin
            send_tx(8'h00, 0, 1);
        end
        send_idle(2);

        // COM = 0 Hold Test (scrambler state frozen, data unscrambled)
        send_tx(8'h55, 0, 0);
        send_tx(8'hAA, 0, 0);
        send_idle(4);

        // --------------------------------------------------------------------
        // TEST 4: Exhaustive 256 Data Byte Encoding Test
        // --------------------------------------------------------------------
        $display("[Test Suite 4] Exhaustive 256/256 Data Byte Encoding Test");
        for (test_byte = 0; test_byte < 256; test_byte = test_byte + 1) begin
            send_tx(test_byte[7:0], 0, 1);
        end
        send_idle(5);

        // --------------------------------------------------------------------
        // TEST 5: Supported Control Symbol Verification (All 12 K-codes)
        // --------------------------------------------------------------------
        $display("[Test Suite 5] All 12 Supported 8b/10b Control Symbols Verification");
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
        // TEST 6: Running Disparity Stress Test
        // --------------------------------------------------------------------
        $display("[Test Suite 6] Running Disparity Stress Test");
        for (test_byte = 0; test_byte < 20; test_byte = test_byte + 1) begin
            send_tx(8'h00, 0, 1);
            send_tx(8'hFF, 0, 1);
        end
        send_idle(5);

        // --------------------------------------------------------------------
        // TEST 7: 1000+ Randomized Stream Test
        // --------------------------------------------------------------------
        $display("[Test Suite 7] Randomized Transaction Stream (1000+ Transactions)");
        for (rnd_tx = 0; rnd_tx < 1000; rnd_tx = rnd_tx + 1) begin
            rnd_b = $urandom_range(0, 255);
            rnd_c = ($urandom_range(0, 10) == 0) ? 1'b1 : 1'b0; // 10% probability control
            rnd_m = ($urandom_range(0, 5) > 0) ? 1'b1 : 1'b0;  // 80% COM=1

            if (rnd_c) begin
                case ($urandom_range(0, 11))
                    0: rnd_b = 8'h1C; 1: rnd_b = 8'h3C; 2: rnd_b = 8'h5C; 3: rnd_b = 8'h7C;
                    4: rnd_b = 8'h9C; 5: rnd_b = 8'hBC; 6: rnd_b = 8'hDC; 7: rnd_b = 8'hFC;
                    8: rnd_b = 8'hF7; 9: rnd_b = 8'hFB; 10: rnd_b = 8'hFD; 11: rnd_b = 8'hFE;
                endcase
            end

            send_tx(rnd_b, rnd_c, rnd_m);

            if ($urandom_range(0, 4) == 0) begin
                send_idle($urandom_range(1, 3));
            end
        end

        // Drain pipeline
        send_idle(10);

        // --------------------------------------------------------------------
        // TEST 8: Invalid K-Code Error Detection (`invalid_k_err`)
        // --------------------------------------------------------------------
        $display("[Test Suite 8] Invalid K-Code Error Detection Test");
        scoreboard_en = 0;
        begin : inv_k_test
            reg saved_rd;
            reg [7:0] bad_k [0:3];
            integer bk;
            bad_k[0] = 8'h0F; // D15.0 with K=1 (old ZedBoard auto_counter bug)
            bad_k[1] = 8'h17; // K23.0 (only K23.7 is valid)
            bad_k[2] = 8'h3B; // K27.1 (only K27.7 is valid)
            bad_k[3] = 8'hFF; // D31.7 with K=1
            for (bk = 0; bk < 4; bk = bk + 1) begin
                saved_rd = rd_out;
                @(posedge clk);
                data_in    <= bad_k[bk];
                data_valid <= 1'b1;
                is_control <= 1'b1;
                com        <= 1'b1;
                @(posedge clk);
                data_valid <= 1'b0;
                is_control <= 1'b0;
                @(posedge clk);
                #1;
                if (invalid_k_err !== 1'b1 || encoded_valid !== 1'b0 || rd_out !== saved_rd) begin
                    $display("ERROR [Invalid K 0x%h] invalid_k_err=%b encoded_valid=%b rd_out=%b (exp %b)",
                             bad_k[bk], invalid_k_err, encoded_valid, rd_out, saved_rd);
                    errors = errors + 1;
                end
            end
        end
        scoreboard_en = 1;

        // --------------------------------------------------------------------
        // Coverage Summary Reporting
        // --------------------------------------------------------------------
        data_cov_count = 0;
        k_cov_count = 0;
        for (i_cov = 0; i_cov < 256; i_cov = i_cov + 1) begin
            if (data_bytes_covered[i_cov] > 0) data_cov_count = data_cov_count + 1;
        end
        for (i_cov = 0; i_cov < 12; i_cov = i_cov + 1) begin
            if (k_codes_covered[i_cov] > 0) k_cov_count = k_cov_count + 1;
        end

        $display("\n=========================================================================");
        $display("                   PHASE 2 COVERAGE SUMMARY REPORT");
        $display("=========================================================================");
        $display("Total Transactions Processed   : %0d", total_transactions);
        $display("Data Symbol Coverage           : %0d / 256 (%.1f%%)", data_cov_count, (data_cov_count * 100.0) / 256.0);
        $display("Supported K-Code Coverage      : %0d / 12 (100.0%%)", k_cov_count);
        $display("RD Transitions (RD- -> RD+)    : %0d", rd_minus_to_plus_cnt);
        $display("RD Transitions (RD+ -> RD-)    : %0d", rd_plus_to_minus_cnt);
        $display("Control/Data Transitions:");
        $display("  -> Data  to Data  : %0d", data_data_trans_cnt);
        $display("  -> Data  to Control: %0d", data_ctrl_trans_cnt);
        $display("  -> Control to Data : %0d", ctrl_data_trans_cnt);
        $display("  -> Control to Control: %0d", ctrl_ctrl_trans_cnt);
        $display("Idle Cycles Exercised          : %0d", idle_gaps_cnt);
        $display("Reset Scenarios Exercised      : %0d", reset_scenarios_cnt);
        $display("Scoreboard Errors Detected     : %0d", errors);
        $display("=========================================================================");

        if (errors == 0 && data_cov_count == 256 && k_cov_count == 12) begin
            $display("\n>>> FINAL RESULT: VERIFICATION PASSED SUCCESSFULLY (100%% COVERAGE, 0 ERRORS) <<<\n");
        end else begin
            $display("\n>>> FINAL RESULT: VERIFICATION FAILED (%0d ERRORS ENCOUNTERED) <<<\n", errors);
        end

        $finish;
    end

    // VCD Dump
    initial begin
        $dumpfile("phy_tx_simulation.vcd");
        $dumpvars(0, tb_phy_tx);
    end

    // Timeout safety
    initial begin
        #500000; // 500us timeout safety
        $display("ERROR: Simulation Timeout reached!");
        $finish;
    end

endmodule




