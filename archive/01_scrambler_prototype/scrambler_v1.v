`timescale 1ns / 1ps

module scrambler_byte_tb;
    // Clock period
    parameter CLK_PERIOD = 10;
    
    // DUT signals
    reg        clk;
    reg        rst_n;
    reg  [7:0] data_in;
    reg        data_valid;
    reg        is_control;
    reg        com;
    wire [7:0] data_out;
    
    // Instantiate the DUT
    scrambler_byte dut (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(data_in),
        .data_valid(data_valid),
        .is_control(is_control),
        .com(com),
        .data_out(data_out)
    );
    
    // Clock generation
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end
    
    // Test stimulus
    initial begin
        // Initialize signals
        rst_n = 0;
        data_in = 8'h00;
        data_valid = 0;
        is_control = 0;
        com = 0;
        
        // Wait for a few clock cycles
        repeat(3) @(posedge clk);
        
        // Release reset
        rst_n = 1;
        @(posedge clk);
        
        // Enable scrambler
        com = 1;
        data_valid = 1;
        
        // Send sequence of zeros (00 00 00 00...)
        repeat(16) begin
            data_in = 8'h00;
            is_control = 0;
            @(posedge clk);
            
            // Display output in TCL console
            $display("Time=%0t ns | data_in=0x%02h | is_control=%b | data_out=0x%02h (binary=%08b)", 
                     $time, data_in, is_control, data_out, data_out);
        end
        
        // Test with control codes (should pass through unchanged)
        $display("\n--- Testing Control Codes (no scrambling) ---");
        repeat(4) begin
            data_in = 8'h00;
            is_control = 1;  // Mark as K-code
            @(posedge clk);
            $display("Time=%0t ns | data_in=0x%02h | is_control=%b | data_out=0x%02h (binary=%08b)", 
                     $time, data_in, is_control, data_out, data_out);
        end
        
        // Test with com disabled (should pass through unchanged)
        $display("\n--- Testing with COM disabled ---");
        com = 0;
        is_control = 0;
        repeat(4) begin
            data_in = 8'h00;
            @(posedge clk);
            $display("Time=%0t ns | data_in=0x%02h | com=%b | data_out=0x%02h (binary=%08b)", 
                     $time, data_in, com, data_out, data_out);
        end
        
        // End simulation
        repeat(3) @(posedge clk);
        $display("\n--- Simulation Complete ---");
        $finish;
    end
    
    // Optional: Waveform dump for viewing in simulator
    initial begin
        $dumpfile("scrambler_byte_tb.vcd");
        $dumpvars(0, scrambler_byte_tb);
    end
    
endmodule