`timescale 1ns / 1ps

// ============================================================================
// Module Name: async_elastic_fifo
// Description: Dual-Clock Asynchronous Gray-Coded Elastic Buffer (CDC FIFO)
//              with USB 3.0 SKP (K28.1) clock-drift compensation.
//              - Gray-coded read/write pointers with 2-FF ASYNC_REG synchronizers
//              - Write-side SKP pair dropping above WATERMARK_HIGH
//              - Read-side elastic hold/refill below WATERMARK_LOW
//              - Startup priming threshold (INIT_PRIMING) before drain begins
// ============================================================================

module async_elastic_fifo #(
    parameter integer DATA_WIDTH     = 11,
    parameter integer ADDR_WIDTH     = 4,
    parameter integer WATERMARK_HIGH = 10,
    parameter integer WATERMARK_LOW  = 4,
    parameter integer INIT_PRIMING   = 8,
    parameter [9:0]   SKP_RD_MINUS   = 10'b001111_1001, // K28.1 RD-
    parameter [9:0]   SKP_RD_PLUS    = 10'b110000_0110  // K28.1 RD+
) (
    // Write Clock Domain (rx_clk)
    input  wire                  wr_clk,
    input  wire                  wr_rst_n,
    input  wire                  wr_valid,
    input  wire [DATA_WIDTH-1:0] wr_data,
    output reg                   skp_dropped,
    output reg                   overflow_err,
    output wire                  fifo_full,

    // Read Clock Domain (sys_clk)
    input  wire                  rd_clk,
    input  wire                  rd_rst_n,
    output reg                   rd_valid,
    output reg  [DATA_WIDTH-1:0] rd_data,
    output reg                   elastic_hold,
    output reg                   underflow_err,
    output wire                  fifo_empty
);

    localparam integer DEPTH = (1 << ADDR_WIDTH);

    // Binary <-> Gray conversion helpers
    function [ADDR_WIDTH:0] bin2gray;
        input [ADDR_WIDTH:0] bin;
        begin
            bin2gray = bin ^ (bin >> 1);
        end
    endfunction

    function [ADDR_WIDTH:0] gray2bin;
        input [ADDR_WIDTH:0] gray;
        integer i;
        reg [ADDR_WIDTH:0] b;
        begin
            b[ADDR_WIDTH] = gray[ADDR_WIDTH];
            for (i = ADDR_WIDTH - 1; i >= 0; i = i - 1)
                b[i] = b[i + 1] ^ gray[i];
            gray2bin = b;
        end
    endfunction

    // Dual-port distributed/block memory
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Write-domain pointers
    reg  [ADDR_WIDTH:0] wr_ptr_bin;
    reg  [ADDR_WIDTH:0] wr_ptr_gray;

    // Read-domain pointers
    reg  [ADDR_WIDTH:0] rd_ptr_bin;
    reg  [ADDR_WIDTH:0] rd_ptr_gray;

    // 2-FF CDC Synchronizers (marked ASYNC_REG for Vivado placement/timing)
    (* ASYNC_REG = "TRUE" *) reg [ADDR_WIDTH:0] rd_ptr_gray_w1;
    (* ASYNC_REG = "TRUE" *) reg [ADDR_WIDTH:0] rd_ptr_gray_w2;

    (* ASYNC_REG = "TRUE" *) reg [ADDR_WIDTH:0] wr_ptr_gray_r1;
    (* ASYNC_REG = "TRUE" *) reg [ADDR_WIDTH:0] wr_ptr_gray_r2;

    always @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            rd_ptr_gray_w1 <= {(ADDR_WIDTH+1){1'b0}};
            rd_ptr_gray_w2 <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            rd_ptr_gray_w1 <= rd_ptr_gray;
            rd_ptr_gray_w2 <= rd_ptr_gray_w1;
        end
    end

    always @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_ptr_gray_r1 <= {(ADDR_WIDTH+1){1'b0}};
            wr_ptr_gray_r2 <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            wr_ptr_gray_r1 <= wr_ptr_gray;
            wr_ptr_gray_r2 <= wr_ptr_gray_r1;
        end
    end

    // Decoded pointer comparisons & fill levels
    wire [ADDR_WIDTH:0] rd_ptr_bin_sync_w = gray2bin(rd_ptr_gray_w2);
    wire [ADDR_WIDTH:0] wr_ptr_bin_sync_r = gray2bin(wr_ptr_gray_r2);

    wire [ADDR_WIDTH:0] wr_fill = wr_ptr_bin - rd_ptr_bin_sync_w;
    wire [ADDR_WIDTH:0] rd_fill = wr_ptr_bin_sync_r - rd_ptr_bin;

    assign fifo_full  = (wr_ptr_gray == {~rd_ptr_gray_w2[ADDR_WIDTH:ADDR_WIDTH-1],
                                          rd_ptr_gray_w2[ADDR_WIDTH-2:0]});
    assign fifo_empty = (rd_ptr_gray == wr_ptr_gray_r2);

    // SKP detection on lower 10 bits of wr_data (symbol[9:0])
    // Drop SKP (K28.1) in RD-preserving pairs so 8b/10b running disparity stays intact.
    reg        skp_pair_second; // Tracks 2nd symbol of a kept SKP pair
    reg        skp_drop_armed;  // Armed after dropping 1st symbol of a SKP pair
    wire [9:0] wr_sym    = wr_data[9:0];
    wire       wr_is_skp = (wr_sym == SKP_RD_MINUS) || (wr_sym == SKP_RD_PLUS);
    wire       start_drop_pair = wr_valid && wr_is_skp && !skp_pair_second && !skp_drop_armed &&
                                 (wr_fill >= WATERMARK_HIGH[ADDR_WIDTH:0]);
    wire       finish_drop_pair = wr_valid && wr_is_skp && skp_drop_armed;
    wire       drop_skp  = start_drop_pair || finish_drop_pair;
    wire       do_write  = wr_valid && !drop_skp && !fifo_full;

    wire [ADDR_WIDTH:0] wr_ptr_bin_next  = wr_ptr_bin + {{ADDR_WIDTH{1'b0}}, 1'b1};
    wire [ADDR_WIDTH:0] wr_ptr_gray_next = bin2gray(wr_ptr_bin_next);

    // Dual-port memory write (no async reset so Vivado avoids CE reset-CDC & infers clean RAM)
    always @(posedge wr_clk) begin
        if (do_write) begin
            mem[wr_ptr_bin[ADDR_WIDTH-1:0]] <= wr_data;
        end
    end

    // Write clock domain pointer & status logic
    always @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_ptr_bin      <= {(ADDR_WIDTH+1){1'b0}};
            wr_ptr_gray     <= {(ADDR_WIDTH+1){1'b0}};
            skp_dropped     <= 1'b0;
            overflow_err    <= 1'b0;
            skp_pair_second <= 1'b0;
            skp_drop_armed  <= 1'b0;
        end else begin
            skp_dropped  <= drop_skp;
            overflow_err <= wr_valid && !drop_skp && fifo_full;

            if (wr_valid) begin
                if (start_drop_pair) begin
                    skp_drop_armed  <= 1'b1;
                    skp_pair_second <= 1'b0;
                end else if (finish_drop_pair) begin
                    skp_drop_armed  <= 1'b0;
                    skp_pair_second <= 1'b0;
                end else if (wr_is_skp) begin
                    skp_drop_armed  <= 1'b0;
                    skp_pair_second <= ~skp_pair_second;
                end else begin
                    skp_drop_armed  <= 1'b0;
                    skp_pair_second <= 1'b0;
                end
            end

            if (do_write) begin
                wr_ptr_bin  <= wr_ptr_bin_next;
                wr_ptr_gray <= wr_ptr_gray_next;
            end
        end
    end

    // Read clock domain logic with priming & low-watermark elastic hold
    reg buf_primed;
    wire can_prime    = (rd_fill >= INIT_PRIMING[ADDR_WIDTH:0]);
    wire low_hold     = buf_primed && (rd_fill <= WATERMARK_LOW[ADDR_WIDTH:0]) && !fifo_empty;
    wire do_read      = (buf_primed || can_prime) && !fifo_empty && !low_hold;

    wire [ADDR_WIDTH:0] rd_ptr_bin_next  = rd_ptr_bin + {{ADDR_WIDTH{1'b0}}, 1'b1};
    wire [ADDR_WIDTH:0] rd_ptr_gray_next = bin2gray(rd_ptr_bin_next);

    always @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_ptr_bin    <= {(ADDR_WIDTH+1){1'b0}};
            rd_ptr_gray   <= {(ADDR_WIDTH+1){1'b0}};
            rd_data       <= {DATA_WIDTH{1'b0}};
            rd_valid      <= 1'b0;
            buf_primed    <= 1'b0;
            elastic_hold  <= 1'b0;
            underflow_err <= 1'b0;
        end else begin
            if (can_prime)
                buf_primed <= 1'b1;

            elastic_hold  <= low_hold;
            underflow_err <= buf_primed && fifo_empty;

            if (do_read) begin
                rd_data     <= mem[rd_ptr_bin[ADDR_WIDTH-1:0]];
                rd_valid    <= 1'b1;
                rd_ptr_bin  <= rd_ptr_bin_next;
                rd_ptr_gray <= rd_ptr_gray_next;
            end else begin
                rd_valid    <= 1'b0;
            end
        end
    end

endmodule
