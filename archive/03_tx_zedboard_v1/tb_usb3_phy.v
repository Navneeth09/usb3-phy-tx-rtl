`timescale 1ns / 1ps

module tb_usb3_phy;

    reg clk;
    reg reset;
    reg enable;
    reg [7:0] data_in;
    reg is_k_code;
    wire [9:0] encoded_out;
    wire valid_out;
    
    // Internal signals to monitor in waveform
    wire [7:0] scrambled_data;
    wire [15:0] lfsr_state;
    
    // Connect internal signals for waveform viewing
    assign scrambled_data = uut.scrambled_data;  // Wire between scrambler and encoder
    assign lfsr_state = uut.scr_inst.lfsr;       // LFSR internal state
    
    // Clock generation - 100MHz (10ns period)
    initial clk = 0;
    always #5 clk = ~clk;
    
    // Instantiate top module
    usb3_phy_top uut(
        .clk(clk),
        .reset(reset),
        .enable(enable),
        .data_in(data_in),
        .is_k_code(is_k_code),
        .encoded_out(encoded_out),
        .valid_out(valid_out)
    );
    
    // Test stimulus - Based on paper Figure 5 and Figure 7
    initial begin
        // Display header
        $display("=== USB 3.0 PHY Layer Testbench ===");
        $display("Testing Scrambler and 8b/10b Encoder");
        $display("Time(ns) | Data_In | Scrambled | LFSR     | Encoded_Out | Valid");
        $display("---------|---------|-----------|----------|-------------|------");
        
        // Initialize signals
        reset = 1;
        enable = 0;
        data_in = 8'h00;
        is_k_code = 0;
        
        // Release reset after 20ns
        #20;
        reset = 0;
        #10;
        enable = 1;
        
        // ============================================
        // TEST CASE 1: Scrambler Verification (Paper Fig. 5)
        // Input: 0x00 repeatedly
        // Expected scrambled outputs: FF, 17, C0, 14, B2, E7
        // ============================================
        $display("\n--- Test Case 1: Scrambler with 0x00 input ---");
        
        #10 data_in = 8'h00; is_k_code = 0;  // Expected scrambled: FF
        #10 data_in = 8'h00; is_k_code = 0;  // Expected scrambled: 17
        #10 data_in = 8'h00; is_k_code = 0;  // Expected scrambled: C0
        #10 data_in = 8'h00; is_k_code = 0;  // Expected scrambled: 14
        #10 data_in = 8'h00; is_k_code = 0;  // Expected scrambled: B2
        #10 data_in = 8'h00; is_k_code = 0;  // Expected scrambled: E7
        
        // ============================================
        // TEST CASE 2: 8b/10b Encoder Verification (Paper Fig. 7)
        // Input: 0x3F (8'b00111111)
        // Expected encoded output: 10'b1010111_1001 = 0x2F9
        // ============================================
        $display("\n--- Test Case 2: 8b/10b Encoder with 0x3F input ---");
        
        #10 data_in = 8'h3F; is_k_code = 0;  // 0b00111111
        
        // ============================================
        // TEST CASE 3: K-Code Test (Control character)
        // K-codes should NOT be scrambled
        // ============================================
        $display("\n--- Test Case 3: K-Code (should bypass scrambler) ---");
        
        #10 is_k_code = 1;
        data_in = 8'hBC;  // K28.5 - Common comma character
        
        #10 is_k_code = 0;  // Back to D-codes
        
        // ============================================
        // TEST CASE 4: Additional Data Patterns
        // ============================================
        $display("\n--- Test Case 4: Various data patterns ---");
        
        #10 data_in = 8'hAA;  // Alternating pattern
        #10 data_in = 8'h55;  // Inverted alternating
        #10 data_in = 8'hFF;  // All ones
        #10 data_in = 8'h00;  // All zeros again
        #10 data_in = 8'h5A;  // Random pattern
        
        // Run for additional time
        #50;
        
        $display("\n=== Simulation Completed Successfully ===");
        $display("\nCheck waveform to verify:");
        $display("1. Scrambled outputs: FF, 17, C0, 14, B2, E7 for 0x00 inputs");
        $display("2. Encoded output for 0x3F should be 10'b1010111001");
        $display("3. K-codes should pass through scrambler unchanged");
        
        $finish;
    end
    
    // Monitor outputs in console (with clock edge detection)
    always @(posedge clk) begin
        if (enable && !reset) begin
            $display("%7t | %h      | %h        | %h   | %b  | %b",
                     $time, data_in, scrambled_data, lfsr_state, 
                     encoded_out, valid_out);
        end
    end
    
    // Generate VCD file for waveform viewing
    initial begin
        $dumpfile("usb3_phy_simulation.vcd");
        $dumpvars(0, tb_usb3_phy);
        
        // Explicitly dump internal signals
        $dumpvars(1, scrambled_data);
        $dumpvars(1, lfsr_state);
        $dumpvars(1, uut.scr_inst.data_out);
        $dumpvars(1, uut.enc_inst.data_out);
    end

endmodule