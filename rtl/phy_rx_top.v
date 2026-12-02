`timescale 1ns / 1ps

module phy_rx_top #(
    parameter ENABLE_COMMA_ALIGN = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [9:0]  encoded_symbol,
    input  wire        encoded_valid,
    input  wire        com,

    output wire [7:0]  decoded_byte,
    output wire        decoded_valid,
    output wire        is_control,
    output wire        decode_error,
    output wire        disparity_error,
    output wire        comma_locked,
    output wire [3:0]  align_offset
);

    // Optional Stage 0: K28.5 Comma Detector & Barrel-Shifter Word Aligner
    wire [9:0] aligned_sym;
    wire       aligned_val;
    reg        com_prev;
    reg        com_aligned;

    generate
        if (ENABLE_COMMA_ALIGN) begin : gen_aligner
            comma_aligner u_aligner (
                .clk(clk),
                .rst_n(rst_n),
                .relock(1'b0),
                .in_valid(encoded_valid),
                .in_symbol(encoded_symbol),
                .aligned_symbol(aligned_sym),
                .aligned_valid(aligned_val),
                .comma_locked(comma_locked),
                .bit_offset(align_offset)
            );

            // Delay com in lockstep with prev_sym -> aligned_symbol (2 stages before Stage 2 com_reg)
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    com_prev    <= 1'b0;
                    com_aligned <= 1'b0;
                end else if (encoded_valid) begin
                    com_prev    <= com;
                    com_aligned <= com_prev;
                end
            end
        end else begin : gen_bypass
            assign aligned_sym  = encoded_symbol;
            assign aligned_val  = encoded_valid;
            assign comma_locked = 1'b1;
            assign align_offset = 4'd0;

            always @(*) begin
                com_prev    = com;
                com_aligned = com;
            end
        end
    endgenerate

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
            com_reg <= com_aligned;
        end
    end

    // Stage 1: 8b/10b Decoder Module (rd_in fed directly from dec_rd_out)
    decoder_10b8b u_decoder (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(aligned_val),
        .din(aligned_sym),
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
