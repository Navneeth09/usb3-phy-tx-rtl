`timescale 1ns / 1ps

// ============================================================================
// Module Name: comma_aligner
// Description: Synthesizable 20-bit sliding-window K28.5 comma detector and
//              10-bit barrel-shifter word aligner for USB 3.0 RX digital PHY.
//              Locks onto K28.5 (RD- 10'b001111_1010 or RD+ 10'b110000_0101)
//              across arbitrary 0..9 bit-slip offsets with deterministic
//              1-valid-word pipeline latency.
// ============================================================================

module comma_aligner (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       relock,          // Pulse high to clear lock and re-hunt for K28.5
    input  wire       in_valid,
    input  wire [9:0] in_symbol,

    output reg  [9:0] aligned_symbol,
    output reg        aligned_valid,
    output reg        comma_locked,
    output reg  [3:0] bit_offset
);

    localparam [9:0] K28_5_RD_MINUS = 10'b001111_1010;
    localparam [9:0] K28_5_RD_PLUS  = 10'b110000_0101;

    reg [9:0]  prev_sym;
    reg        have_prev;

    // 20-bit window: MSB = oldest received bits, LSB = newest received bits
    wire [19:0] window = {prev_sym, in_symbol};

    // Combinational 10-way comma search across offsets 0..9 (constant slices for tool stability)
    wire [9:0] cand [0:9];
    assign cand[0] = window[19:10];
    assign cand[1] = window[18:9];
    assign cand[2] = window[17:8];
    assign cand[3] = window[16:7];
    assign cand[4] = window[15:6];
    assign cand[5] = window[14:5];
    assign cand[6] = window[13:4];
    assign cand[7] = window[12:3];
    assign cand[8] = window[11:2];
    assign cand[9] = window[10:1];

    reg        comma_found;
    reg [3:0]  detected_offset;
    integer    k;

    always @(*) begin
        comma_found     = 1'b0;
        detected_offset = 4'd0;
        for (k = 0; k < 10; k = k + 1) begin
            if (!comma_found && (cand[k] == K28_5_RD_MINUS || cand[k] == K28_5_RD_PLUS)) begin
                comma_found     = 1'b1;
                detected_offset = k[3:0];
            end
        end
    end

    // Barrel-shifter output mux for active offset
    wire [3:0] active_offset = comma_locked ? bit_offset : detected_offset;
    reg  [9:0] shifted_sym;

    always @(*) begin
        case (active_offset)
            4'd0:    shifted_sym = window[19:10];
            4'd1:    shifted_sym = window[18:9];
            4'd2:    shifted_sym = window[17:8];
            4'd3:    shifted_sym = window[16:7];
            4'd4:    shifted_sym = window[15:6];
            4'd5:    shifted_sym = window[14:5];
            4'd6:    shifted_sym = window[13:4];
            4'd7:    shifted_sym = window[12:3];
            4'd8:    shifted_sym = window[11:2];
            4'd9:    shifted_sym = window[10:1];
            default: shifted_sym = window[19:10];
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prev_sym       <= 10'd0;
            have_prev      <= 1'b0;
            aligned_symbol <= 10'd0;
            aligned_valid  <= 1'b0;
            comma_locked   <= 1'b0;
            bit_offset     <= 4'd0;
        end else if (relock) begin
            have_prev      <= 1'b0;
            aligned_symbol <= 10'd0;
            aligned_valid  <= 1'b0;
            comma_locked   <= 1'b0;
            bit_offset     <= 4'd0;
        end else begin
            aligned_valid <= 1'b0;
            if (in_valid) begin
                prev_sym  <= in_symbol;
                have_prev <= 1'b1;

                if (have_prev) begin
                    if (comma_locked) begin
                        aligned_symbol <= shifted_sym;
                        aligned_valid  <= 1'b1;
                    end else if (comma_found) begin
                        comma_locked   <= 1'b1;
                        bit_offset     <= detected_offset;
                        aligned_symbol <= shifted_sym;
                        aligned_valid  <= 1'b1;
                    end
                end
            end
        end
    end

endmodule
