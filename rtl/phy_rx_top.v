`timescale 1ns / 1ps

module phy_rx_top (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [9:0]  encoded_symbol,
    input  wire        encoded_valid,
    input  wire        com,

    output wire [7:0]  decoded_byte,
    output wire        decoded_valid,
    output wire        is_control,
    output wire        decode_error,
    output wire        disparity_error
);

    // Stage 1 Decoder Outputs & Disparity Tracking Wire
    wire [7:0] dec_byte;
    wire       dec_valid;
    wire       dec_is_control;
    wire       dec_decode_err;
    wire       dec_disp_err;
    wire       dec_rd_out;
    reg        com_reg;

    // Register com to align Stage 1 to Stage 2 pipeline
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            com_reg <= 1'b0;
        end else begin
            com_reg <= com;
        end
    end

    // Stage 1: 8b/10b Decoder Module (rd_in fed directly from dec_rd_out)
    decoder_10b8b u_decoder (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(encoded_valid),
        .din(encoded_symbol),
        .rd_in(dec_rd_out),
        .dout(dec_byte),
        .dout_valid(dec_valid),
        .is_k(dec_is_control),
        .decode_err(dec_decode_err),
        .disp_err(dec_disp_err),
        .rd_out(dec_rd_out)
    );

    // Stage 2: PRBS-16 Descrambler Module
    descrambler_byte u_descrambler (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(dec_byte),
        .data_valid(dec_valid),
        .is_control(dec_is_control),
        .com(com_reg),
        .decode_err_in(dec_decode_err),
        .disp_err_in(dec_disp_err),
        .data_out(decoded_byte),
        .valid_out(decoded_valid),
        .is_control_out(is_control),
        .decode_err_out(decode_error),
        .disp_err_out(disparity_error)
    );

endmodule
