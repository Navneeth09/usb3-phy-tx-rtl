`timescale 1ns / 1ps

// ============================================================================
// Module Name: phy_rx_cdc_top
// Description: Dual-Clock USB 3.0 Digital PHY Receiver Datapath
//              rx_clk domain : K28.5 Comma Aligner + Barrel Shifter -> Elastic FIFO Write
//              sys_clk domain: Elastic FIFO Read -> 8b/10b Decoder -> PRBS-16 Descrambler
// ============================================================================

module phy_rx_cdc_top #(
    parameter integer ENABLE_COMMA_ALIGN = 1
) (
    // Channel / Recovered Clock Domain (rx_clk)
    input  wire        rx_clk,
    input  wire        rx_rst_n,
    input  wire        relock,
    input  wire [9:0]  encoded_symbol,
    input  wire        encoded_valid,
    input  wire        com,

    // Local System Clock Domain (sys_clk)
    input  wire        sys_clk,
    input  wire        sys_rst_n,

    // Decoded Output & Status (sys_clk domain)
    output wire [7:0]  decoded_byte,
    output wire        decoded_valid,
    output wire        is_control,
    output wire        decode_error,
    output wire        disparity_error,

    // Comma Aligner & Elastic Buffer Status
    output wire        comma_locked,
    output wire [3:0]  align_offset,
    output wire        skp_dropped,
    output wire        elastic_hold,
    output wire        fifo_overflow,
    output wire        fifo_underflow
);

    // ------------------------------------------------------------------------
    // Stage 0 (rx_clk): Optional K28.5 Comma Detector & Word Aligner
    // ------------------------------------------------------------------------
    wire [9:0] aligned_sym;
    wire       aligned_val;
    reg        com_prev;
    reg        com_aligned;

    generate
        if (ENABLE_COMMA_ALIGN) begin : gen_aligner
            comma_aligner u_aligner (
                .clk(rx_clk),
                .rst_n(rx_rst_n),
                .relock(relock),
                .in_valid(encoded_valid),
                .in_symbol(encoded_symbol),
                .aligned_symbol(aligned_sym),
                .aligned_valid(aligned_val),
                .comma_locked(comma_locked),
                .bit_offset(align_offset)
            );

            always @(posedge rx_clk or negedge rx_rst_n) begin
                if (!rx_rst_n) begin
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

    // ------------------------------------------------------------------------
    // Stage 1 (rx_clk -> sys_clk): Dual-Clock Async Gray-FIFO Elastic Buffer
    // ------------------------------------------------------------------------
    wire [10:0] fifo_rd_data;
    wire        fifo_rd_valid;
    wire        fifo_full;
    wire        fifo_empty;

    async_elastic_fifo #(
        .DATA_WIDTH(11),
        .ADDR_WIDTH(4),
        .WATERMARK_HIGH(10),
        .WATERMARK_LOW(4),
        .INIT_PRIMING(8)
    ) u_elastic_fifo (
        .wr_clk(rx_clk),
        .wr_rst_n(rx_rst_n),
        .wr_valid(aligned_val),
        .wr_data({com_aligned, aligned_sym}),
        .skp_dropped(skp_dropped),
        .overflow_err(fifo_overflow),
        .fifo_full(fifo_full),

        .rd_clk(sys_clk),
        .rd_rst_n(sys_rst_n),
        .rd_valid(fifo_rd_valid),
        .rd_data(fifo_rd_data),
        .elastic_hold(elastic_hold),
        .underflow_err(fifo_underflow),
        .fifo_empty(fifo_empty)
    );

    wire       cdc_com = fifo_rd_data[10];
    wire [9:0] cdc_sym = fifo_rd_data[9:0];

    // ------------------------------------------------------------------------
    // Stage 2 (sys_clk): 8b/10b Decoder & Running Disparity Checker
    // ------------------------------------------------------------------------
    wire [7:0] dec_byte;
    wire       dec_valid;
    wire       dec_is_control;
    wire       dec_decode_err;
    wire       dec_disp_err;
    wire       dec_rd_out;
    reg        com_stage2;

    always @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n)
            com_stage2 <= 1'b0;
        else if (fifo_rd_valid)
            com_stage2 <= cdc_com;
    end

    decoder_10b8b u_decoder (
        .clk(sys_clk),
        .rst_n(sys_rst_n),
        .in_valid(fifo_rd_valid),
        .din(cdc_sym),
        .rd_in(dec_rd_out),
        .dout(dec_byte),
        .dout_valid(dec_valid),
        .is_k(dec_is_control),
        .decode_err(dec_decode_err),
        .disp_err(dec_disp_err),
        .rd_out(dec_rd_out)
    );

    // ------------------------------------------------------------------------
    // Stage 3 (sys_clk): PRBS-16 Descrambler
    // ------------------------------------------------------------------------
    descrambler_byte u_descrambler (
        .clk(sys_clk),
        .rst_n(sys_rst_n),
        .data_in(dec_byte),
        .data_valid(dec_valid),
        .is_control(dec_is_control),
        .com(com_stage2),
        .decode_err_in(dec_decode_err),
        .disp_err_in(dec_disp_err),
        .data_out(decoded_byte),
        .valid_out(decoded_valid),
        .is_control_out(is_control),
        .decode_err_out(decode_error),
        .disp_err_out(disparity_error)
    );

endmodule
