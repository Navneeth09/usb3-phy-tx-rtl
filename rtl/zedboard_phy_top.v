`timescale 1ns / 1ps

// ============================================================================
// Module Name: zedboard_phy_top
// Description: Top-Level FPGA Integration Wrapper for USB 3.0 Digital PHY
//              (TX -> RX Closed Digital Loopback on Avnet ZedBoard)
// Target Part: xc7z020clg484-1
// ============================================================================

module zedboard_phy_top #(
    parameter integer AUTO_TIMER_MAX = 24'd9_999_999
) (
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
    output reg         led_error           // LD7 (Decode, Disparity, or Invalid-K Error)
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
    // 2. Input Synchronizers & One-Shot Button Pulse Generator
    // ------------------------------------------------------------------------
    reg       btn_sync_0,  btn_sync_1,  btn_sync_2;
    reg       ctrl_sync_0, ctrl_sync_1;
    reg       auto_sync_0, auto_sync_1;
    reg [7:0] sw_sync_0,   sw_sync_1;

    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            btn_sync_0  <= 1'b0;  btn_sync_1  <= 1'b0;  btn_sync_2  <= 1'b0;
            ctrl_sync_0 <= 1'b0;  ctrl_sync_1 <= 1'b0;
            auto_sync_0 <= 1'b0;  auto_sync_1 <= 1'b0;
            sw_sync_0   <= 8'h00; sw_sync_1   <= 8'h00;
        end else begin
            btn_sync_0  <= btn_send;     btn_sync_1  <= btn_sync_0;  btn_sync_2 <= btn_sync_1;
            ctrl_sync_0 <= btn_control;  ctrl_sync_1 <= ctrl_sync_0;
            auto_sync_0 <= sw_auto_mode; auto_sync_1 <= auto_sync_0;
            sw_sync_0   <= sw_data_in;   sw_sync_1   <= sw_sync_0;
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
            if (auto_timer >= AUTO_TIMER_MAX) begin // Default 100MHz / 10M = 10Hz
                auto_timer   <= 24'd0;
                auto_counter <= auto_counter + 1'b1;
                auto_pulse   <= 1'b1;
            end else begin
                auto_timer   <= auto_timer + 1'b1;
                auto_pulse   <= 1'b0;
            end
        end
    end

    // Mux Tx Inputs based on sw_auto_mode; emit valid K28.5 (8'hBC) on every 16th word
    wire       auto_is_k     = (auto_counter[3:0] == 4'hF);
    wire [7:0] tx_data_in    = (auto_sync_1) ? (auto_is_k ? 8'hBC : auto_counter) : sw_sync_1;
    wire       tx_is_control = (auto_sync_1) ? auto_is_k : ctrl_sync_1;
    wire       tx_data_valid = (auto_sync_1) ? auto_pulse : btn_pulse;

    // ------------------------------------------------------------------------
    // 4. Instantiate Verified PHY TX Top Module
    // ------------------------------------------------------------------------
    wire [7:0] tx_scrambled_byte;
    wire       tx_scrambled_valid;
    wire [9:0] tx_encoded_symbol;
    wire       tx_encoded_valid;
    wire       tx_rd_out;
    wire       tx_invalid_k_err;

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
        .rd_out(tx_rd_out),
        .invalid_k_err(tx_invalid_k_err)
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
    //    T0: u_tx samples tx_data_in, exp_*_pipe[0] captures tx_data_in
    //    T1: exp_*_pipe[1] <= exp_*_pipe[0]
    //    T2: exp_*_pipe[2] <= exp_*_pipe[1]
    //    T3: exp_*_pipe[3] <= exp_*_pipe[2]; u_rx outputs rx_decoded_valid=1
    //    T4: rx_decoded_byte matches exp_byte_pipe[3]
    // ------------------------------------------------------------------------
    reg [7:0] exp_byte_pipe [0:3];
    reg       exp_ctrl_pipe [0:3];

    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            exp_byte_pipe[0] <= 8'h00; exp_ctrl_pipe[0] <= 1'b0;
            exp_byte_pipe[1] <= 8'h00; exp_ctrl_pipe[1] <= 1'b0;
            exp_byte_pipe[2] <= 8'h00; exp_ctrl_pipe[2] <= 1'b0;
            exp_byte_pipe[3] <= 8'h00; exp_ctrl_pipe[3] <= 1'b0;
        end else begin
            if (tx_data_valid) begin
                exp_byte_pipe[0] <= tx_data_in;
                exp_ctrl_pipe[0] <= tx_is_control;
            end
            exp_byte_pipe[1] <= exp_byte_pipe[0]; exp_ctrl_pipe[1] <= exp_ctrl_pipe[0];
            exp_byte_pipe[2] <= exp_byte_pipe[1]; exp_ctrl_pipe[2] <= exp_ctrl_pipe[1];
            exp_byte_pipe[3] <= exp_byte_pipe[2]; exp_ctrl_pipe[3] <= exp_ctrl_pipe[2];
        end
    end

    always @(posedge clk_100mhz or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            led_recovered_byte  <= 5'b00000;
            led_valid           <= 1'b0;
            led_match           <= 1'b0;
            led_error           <= 1'b0;
        end else begin
            if (tx_invalid_k_err) begin
                led_valid <= 1'b0;
                led_match <= 1'b0;
                led_error <= 1'b1;
            end else if (rx_decoded_valid) begin
                led_recovered_byte  <= rx_decoded_byte[4:0];
                led_valid           <= 1'b1;
                led_match           <= (rx_decoded_byte == exp_byte_pipe[3]) && (rx_is_control == exp_ctrl_pipe[3]);
                led_error           <= rx_decode_error || rx_disparity_error;
            end
        end
    end

endmodule
