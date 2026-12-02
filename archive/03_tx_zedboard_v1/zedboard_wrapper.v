`timescale 1ns / 1ps

module zedboard_wrapper(
    input wire clk,              // 100MHz clock
    input wire reset,
    input wire enable,
    input wire is_k_code,
    input wire [7:0] data_in,
    output wire [7:0] encoded_out,
    output wire valid_out
);

    // ========================================================================
    // Clock Divider: 100MHz → 2Hz (updates every 0.5 seconds)
    // ========================================================================
    reg [25:0] counter;
    reg slow_clk;
    
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            counter <= 26'd0;
            slow_clk <= 1'b0;
        end
        else begin
            if (counter == 26'd25_000_000) begin  // 25M cycles = 0.25 sec
                counter <= 26'd0;
                slow_clk <= ~slow_clk;
            end
            else begin
                counter <= counter + 1;
            end
        end
    end
    
    // ========================================================================
    // USB 3.0 PHY with SLOW clock
    // ========================================================================
    wire [9:0] full_encoded_out;
    
    usb3_phy_top uut (
        .clk(slow_clk),          // 2 Hz clock instead of 100 MHz
        .reset(reset),
        .enable(enable),
        .data_in(data_in),
        .is_k_code(is_k_code),
        .encoded_out(full_encoded_out),
        .valid_out(valid_out)
    );
    
    assign encoded_out = full_encoded_out[7:0];

endmodule