`timescale 1ns / 1ps
// phy_tx_top.v
// Top-level transmit pipeline: scrambler_byte -> encoder_8b10b
// Inputs:
//   clk, rst_n        : clock and active-low reset
//   data_in[7:0]      : parallel input byte
//   data_valid        : 1-clock pulse when data_in is valid
//   is_control        : 1 if input byte is a control/K-code (bypass scrambler)
//   com               : scrambler enable (COM signal)
// Outputs:
//   scrambled_byte[7:0] : byte after scrambler (or bypass for K-codes)
//   scrambled_valid     : same as data_valid when scrambler produced output
//   encoded_symbol[9:0] : 10-bit encoded symbol produced by the 8b/10b encoder
//   encoded_valid       : output valid from encoder (1 clk after in_valid, as implemented)
//   rd_out              : running disparity status (1 => RD+, 0 => RD-)

module phy_tx_top (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  data_in,
    input  wire        data_valid,
    input  wire        is_control,
    input  wire        com,

    output wire [7:0]  scrambled_byte,
    output wire        scrambled_valid,
    output wire [9:0]  encoded_symbol,
    output wire        encoded_valid,
    output wire        rd_out
);

    // Internal wires
    wire [7:0] scr_out;
    // We assume scrambler produces output on the same cycle data_valid is asserted
    // (that's how scrambler_byte we've used is designed). So we forward the same valid.
    wire scr_v;

    assign scr_v = data_valid && com; // scrambler produces scrambled output only when enabled by COM
    // If COM==0 but you still want encoder to receive raw bytes, set scr_v = data_valid;

    // instantiate scrambler_byte
    scrambler_byte scrambler_inst (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(data_in),
        .data_valid(data_valid),
        .is_control(is_control),
        .com(com),
        .data_out(scr_out)
    );

    // connect outputs
    assign scrambled_byte  = scr_out;
    assign scrambled_valid = data_valid; // scrambler latches output when data_valid is asserted

    // instantiate encoder_8b10b
    encoder_8b10b encoder_inst (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(scrambled_valid),
        .din(scrambled_byte),
        .in_k(is_control),
        .dout(encoded_symbol),
        .dout_valid(encoded_valid),
        .rd_out(rd_out)
    );

endmodule