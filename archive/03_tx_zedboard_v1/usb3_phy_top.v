`timescale 1ns / 1ps
module usb3_phy_top(
    input wire clk,
    input wire reset,
    input wire enable,
    input wire [7:0] data_in,
    input wire is_k_code,
    output wire [9:0] encoded_out,
    output wire valid_out
);

    wire [7:0] scrambled_data;
    
    // Instantiate Scrambler
    scrambler scr_inst(
        .clk(clk),
        .reset(reset),
        .enable(enable),
        .data_in(data_in),
        .is_k_code(is_k_code),
        .data_out(scrambled_data)
    );
    
    // Instantiate 8b/10b Encoder
    encoder_8b10b enc_inst(
        .clk(clk),
        .reset(reset),
        .enable(enable),
        .data_in(scrambled_data),
        .k_in(is_k_code),
        .data_out(encoded_out),
        .valid_out(valid_out)
    );

endmodule