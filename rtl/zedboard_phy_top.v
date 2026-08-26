`timescale 1ns / 1ps

// ============================================================================
// Module Name: zedboard_phy_top
// Description: Top-Level FPGA Integration Wrapper for USB 3.0 Digital PHY
//              (TX -> RX Closed Digital Loopback on Avnet ZedBoard)
// Target Part: xc7z020clg484-1
// ============================================================================

module zedboard_phy_top (
    // Clock & Active-Low Reset
    input  wire        clk_100mhz,
    input  wire        ext_rst_n,

    // Manual Test Controls
    input  wire [7:0]  sw_data_in,
    input  wire        btn_control,  // BTNL = Control character flag
    input  wire        btn_send,     // BTNU = Send manual transaction pulse
    input  wire        sw_auto_mode, // SW7 = 1: Auto 10Hz stream, 0: Manual switch/button stream

    // FPGA Board Display Outputs (8 LEDs: LD0..LD7)
    output reg  [4:0]  led_recovered_byte, // LD0..LD4 (Recovered byte bits [4:0])
    output reg         led_valid,          // LD5 (Decoded Valid flag)
    output reg         led_match,          // LD6 (Payload & Control Match)
    output reg         led_error           // LD7 (Decode or Disparity Error)
);

    // ------------------------------------------------------------------------
    // 1. Clock Buffer & Synchronous Reset Pipeline
    // ------------------------------------------------------------------------
    reg rst_sync_0, rst_sync_1;
    always @(posedge clk_100mhz or negedge ext_rst_n) begin
        if (!ext_rst_n) begin
            rst_sync_0 <= 1'b0;
            rst_sync_1 <= 1'b0;
        end else begin
            rst_sync_0 <= 1'b1;
            rst_sync_1 <= rst_sync_0;
        end
    end
    wire sys_rst_n = rst_sync_1;

    // ------------------------------------------------------------------------
    // 2. Button Synchronizer & One-Shot Pulse Generator
    // ------------------------------------------------------------------------
    reg btn_sync_0, btn_sync_1, btn_sync_2;
    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            btn_sync_0 <= 1'b0;
            btn_sync_1 <= 1'b0;
            btn_sync_2 <= 1'b0;
        end else begin
            btn_sync_0 <= btn_send;
            btn_sync_1 <= btn_sync_0;
            btn_sync_2 <= btn_sync_1;
        end
    end
    wire btn_pulse = (btn_sync_1 && !btn_sync_2);

    // ------------------------------------------------------------------------
    // 3. Auto-Stimulus Generator (10Hz Timer for Visible Board LED Flashing)
    // ------------------------------------------------------------------------
    reg [23:0] auto_timer;
    reg [7:0]  auto_counter;
    reg        auto_pulse;

    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            auto_timer   <= 24'd0;
            auto_counter <= 8'h00;
            auto_pulse   <= 1'b0;
        end else begin
            if (auto_timer >= 24'd9_999_999) begin // 100MHz / 10M = 10Hz (0.1 second interval)
                auto_timer   <= 24'd0;
                auto_counter <= auto_counter + 1'b1;
                auto_pulse   <= 1'b1;
            end else begin
                auto_timer   <= auto_timer + 1'b1;
                auto_pulse   <= 1'b0;
            end
        end
    end

    // Mux Tx Inputs based on sw_auto_mode
    wire [7:0] tx_data_in    = (sw_auto_mode) ? auto_counter : sw_data_in;
    wire       tx_is_control = (sw_auto_mode) ? (auto_counter[3:0] == 4'hF) : btn_control;
    wire       tx_data_valid = (sw_auto_mode) ? auto_pulse   : btn_pulse;

    // ------------------------------------------------------------------------
    // 4. Instantiate Verified PHY TX Top Module
    // ------------------------------------------------------------------------
    wire [7:0] tx_scrambled_byte;
    wire       tx_scrambled_valid;
    wire [9:0] tx_encoded_symbol;
    wire       tx_encoded_valid;
    wire       tx_rd_out;

    phy_tx_top u_tx (
        .clk(clk_100mhz),
        .rst_n(sys_rst_n),
        .data_in(tx_data_in),
        .data_valid(tx_data_valid),
        .is_control(tx_is_control),
        .com(1'b1), // Active scrambling enabled
        .scrambled_byte(tx_scrambled_byte),
        .scrambled_valid(tx_scrambled_valid),
        .encoded_symbol(tx_encoded_symbol),
        .encoded_valid(tx_encoded_valid),
        .rd_out(tx_rd_out)
    );

    // ------------------------------------------------------------------------
    // 5. Digital Loopback Channel Connection (TX -> RX)
    // ------------------------------------------------------------------------
    wire [9:0] channel_encoded_symbol = tx_encoded_symbol;
    wire       channel_encoded_valid  = tx_encoded_valid;

    // ------------------------------------------------------------------------
    // 6. Instantiate Verified PHY RX Top Module
    // ------------------------------------------------------------------------
    wire [7:0] rx_decoded_byte;
    wire       rx_decoded_valid;
    wire       rx_is_control;
    wire       rx_decode_error;
    wire       rx_disparity_error;

    phy_rx_top u_rx (
        .clk(clk_100mhz),
        .rst_n(sys_rst_n),
        .encoded_symbol(channel_encoded_symbol),
        .encoded_valid(channel_encoded_valid),
        .com(1'b1), // Active descrambling enabled
        .decoded_byte(rx_decoded_byte),
        .decoded_valid(rx_decoded_valid),
        .is_control(rx_is_control),
        .decode_error(rx_decode_error),
        .disparity_error(rx_disparity_error)
    );

    // ------------------------------------------------------------------------
    // 7. Output Display & Verification Registering (4-Cycle Pipeline Matching)
    // ------------------------------------------------------------------------
    reg [7:0] exp_byte_pipe [0:4];
    reg       exp_ctrl_pipe [0:4];

    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            exp_byte_pipe[0] <= 8'h00; exp_ctrl_pipe[0] <= 1'b0;
            exp_byte_pipe[1] <= 8'h00; exp_ctrl_pipe[1] <= 1'b0;
            exp_byte_pipe[2] <= 8'h00; exp_ctrl_pipe[2] <= 1'b0;
            exp_byte_pipe[3] <= 8'h00; exp_ctrl_pipe[3] <= 1'b0;
            exp_byte_pipe[4] <= 8'h00; exp_ctrl_pipe[4] <= 1'b0;
        end else begin
            if (tx_data_valid) begin
                exp_byte_pipe[0] <= tx_data_in;
                exp_ctrl_pipe[0] <= tx_is_control;
            end
            exp_byte_pipe[1] <= exp_byte_pipe[0]; exp_ctrl_pipe[1] <= exp_ctrl_pipe[0];
            exp_byte_pipe[2] <= exp_byte_pipe[1]; exp_ctrl_pipe[2] <= exp_ctrl_pipe[1];
            exp_byte_pipe[3] <= exp_byte_pipe[2]; exp_ctrl_pipe[3] <= exp_ctrl_pipe[2];
            exp_byte_pipe[4] <= exp_byte_pipe[3]; exp_ctrl_pipe[4] <= exp_ctrl_pipe[3];
        end
    end

    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            led_recovered_byte  <= 5'b00000;
            led_valid           <= 1'b0;
            led_match           <= 1'b0;
            led_error           <= 1'b0;
        end else begin
            if (rx_decoded_valid) begin
                led_recovered_byte  <= rx_decoded_byte[4:0];
                led_valid           <= 1'b1;
                led_match           <= (rx_decoded_byte == exp_byte_pipe[4]) && (rx_is_control == exp_ctrl_pipe[4]);
                led_error           <= rx_decode_error || rx_disparity_error;
            end
        end
    end

endmodule
