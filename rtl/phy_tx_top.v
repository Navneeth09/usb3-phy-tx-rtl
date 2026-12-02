`timescale 1ns / 1ps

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
    output wire        rd_out,
    output wire        invalid_k_err
);

    wire [7:0] scr_byte;
    wire       scr_valid;
    wire       scr_is_control;

    scrambler_byte u_scrambler (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(data_in),
        .data_valid(data_valid),
        .is_control(is_control),
        .com(com),
        .data_out(scr_byte),
        .valid_out(scr_valid),
        .is_control_out(scr_is_control)
    );

    assign scrambled_byte  = scr_byte;
    assign scrambled_valid = scr_valid;

    encoder_8b10b u_encoder (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(scr_valid),
        .din(scr_byte),
        .in_k(scr_is_control),
        .dout(encoded_symbol),
        .dout_valid(encoded_valid),
        .rd_out(rd_out),
        .invalid_k_err(invalid_k_err)
    );

endmodule

