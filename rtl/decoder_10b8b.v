`timescale 1ns / 1ps

module decoder_10b8b (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        in_valid,
    input  wire [9:0]  din,
    input  wire        rd_in,
    output reg  [7:0]  dout,
    output reg         dout_valid,
    output reg         is_k,
    output reg         decode_err,
    output reg         disp_err,
    output reg         rd_out
);

    wire [5:0] code6 = din[9:4];
    wire [3:0] code4 = din[3:0];

    reg [4:0] dec_e5;
    reg [2:0] dec_e3;
    reg       dec_is_k;
    reg       dec_decode_err;
    reg       dec_disp_err;
    reg       rd_mid;
    reg       next_rd;
    reg       exp_rd_code6; // Expected RD for 6b sub-block: 0=RD-, 1=RD+
    reg       exp_rd_code4; // Expected RD for 4b sub-block: 0=RD-, 1=RD+

    // Disparity helper: returns ones count minus zeros count
    function integer disp_calc;
        input [9:0] code;
        integer ones, i;
        begin
            ones = 0;
            for (i = 0; i < 10; i = i + 1) begin
                if (code[i]) ones = ones + 1;
            end
            disp_calc = ones - (10 - ones);
        end
    endfunction

    integer disp_val;

    // Single Unified Combinational Decoding & Disparity Block
    always @(*) begin
        // Default assignments to prevent latch inference
        dec_e5         = 5'd0;
        dec_e3         = 3'd0;
        dec_is_k       = 1'b0;
        dec_decode_err = 1'b0;
        dec_disp_err   = 1'b0;
        exp_rd_code6   = rd_in;
        exp_rd_code4   = rd_in;
        rd_mid         = rd_in;

        // --------------------------------------------------------------------
        // Stage A: 6b Sub-block Decoding (code6 -> e5, is_k, rd_mid)
        // --------------------------------------------------------------------
        case (code6)
            // K28 Control Code Group
            6'b001111: begin dec_e5 = 5'd28; dec_is_k = 1'b1; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b110000: begin dec_e5 = 5'd28; dec_is_k = 1'b1; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end

            // Data Symbols D0 - D31
            6'b100111: begin dec_e5 = 5'd0;  exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b011000: begin dec_e5 = 5'd0;  exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b011101: begin dec_e5 = 5'd1;  exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b100010: begin dec_e5 = 5'd1;  exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b101101: begin dec_e5 = 5'd2;  exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b010010: begin dec_e5 = 5'd2;  exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b110001: begin dec_e5 = 5'd3;  exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b110101: begin dec_e5 = 5'd4;  exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b001010: begin dec_e5 = 5'd4;  exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b101001: begin dec_e5 = 5'd5;  exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b011001: begin dec_e5 = 5'd6;  exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b000111: begin dec_e5 = 5'd7;  exp_rd_code6 = 1'b0; rd_mid = 1'b0; end
            6'b111000: begin dec_e5 = 5'd7;  exp_rd_code6 = 1'b1; rd_mid = 1'b1; end
            6'b111001: begin dec_e5 = 5'd8;  exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b000110: begin dec_e5 = 5'd8;  exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b100101: begin dec_e5 = 5'd9;  exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b010101: begin dec_e5 = 5'd10; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b110100: begin dec_e5 = 5'd11; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b001101: begin dec_e5 = 5'd12; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b101100: begin dec_e5 = 5'd13; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b011100: begin dec_e5 = 5'd14; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b010111: begin dec_e5 = 5'd15; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b101000: begin dec_e5 = 5'd15; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b011011: begin dec_e5 = 5'd16; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b100100: begin dec_e5 = 5'd16; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b100011: begin dec_e5 = 5'd17; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b010011: begin dec_e5 = 5'd18; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b110010: begin dec_e5 = 5'd19; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b001011: begin dec_e5 = 5'd20; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b101010: begin dec_e5 = 5'd21; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b011010: begin dec_e5 = 5'd22; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b111010: begin dec_e5 = 5'd23; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b000101: begin dec_e5 = 5'd23; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b110011: begin dec_e5 = 5'd24; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b001100: begin dec_e5 = 5'd24; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b100110: begin dec_e5 = 5'd25; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b010110: begin dec_e5 = 5'd26; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b110110: begin dec_e5 = 5'd27; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b001001: begin dec_e5 = 5'd27; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b001110: begin dec_e5 = 5'd28; exp_rd_code6 = rd_in; rd_mid = rd_in; end
            6'b101110: begin dec_e5 = 5'd29; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b010001: begin dec_e5 = 5'd29; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b011110: begin dec_e5 = 5'd30; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b100001: begin dec_e5 = 5'd30; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            6'b101011: begin dec_e5 = 5'd31; exp_rd_code6 = 1'b0; rd_mid = 1'b1; end
            6'b010100: begin dec_e5 = 5'd31; exp_rd_code6 = 1'b1; rd_mid = 1'b0; end
            default:   begin dec_e5 = 5'd0;  exp_rd_code6 = rd_in; rd_mid = rd_in; dec_decode_err = 1'b1; end
        endcase

        // --------------------------------------------------------------------
        // Stage B: Check for K23.7, K27.7, K29.7, K30.7 Control Codes
        // --------------------------------------------------------------------
        if (!dec_is_k && (dec_e5 == 5'd23 || dec_e5 == 5'd27 || dec_e5 == 5'd29 || dec_e5 == 5'd30) &&
            (code4 == 4'b0111 || code4 == 4'b1000)) begin
            dec_is_k = 1'b1;
        end

        // --------------------------------------------------------------------
        // Stage C: 4b Sub-block Decoding (code4 -> e3)
        // --------------------------------------------------------------------
        exp_rd_code4 = rd_mid;
        if (dec_is_k) begin
            // K-code 4b Decoding
            case (code4)
                4'b0100: begin dec_e3 = 3'd0; exp_rd_code4 = 1'b1; end
                4'b1011: begin dec_e3 = 3'd0; exp_rd_code4 = 1'b0; end
                4'b1001: begin dec_e3 = (rd_mid == 1'b1) ? 3'd1 : 3'd6; exp_rd_code4 = (rd_mid == 1'b1) ? 1'b1 : 1'b0; end
                4'b0110: begin dec_e3 = (rd_mid == 1'b1) ? 3'd6 : 3'd1; exp_rd_code4 = (rd_mid == 1'b1) ? 1'b1 : 1'b0; end
                4'b0101: begin dec_e3 = (rd_mid == 1'b1) ? 3'd2 : 3'd5; exp_rd_code4 = (rd_mid == 1'b1) ? 1'b1 : 1'b0; end
                4'b1010: begin dec_e3 = (rd_mid == 1'b1) ? 3'd5 : 3'd2; exp_rd_code4 = (rd_mid == 1'b1) ? 1'b1 : 1'b0; end
                4'b1100: begin dec_e3 = 3'd3; exp_rd_code4 = 1'b1; end
                4'b0011: begin dec_e3 = 3'd3; exp_rd_code4 = 1'b0; end
                4'b1101: begin dec_e3 = 3'd4; exp_rd_code4 = 1'b1; end
                4'b0010: begin dec_e3 = 3'd4; exp_rd_code4 = 1'b0; end
                4'b0111: begin dec_e3 = 3'd7; exp_rd_code4 = 1'b1; end
                4'b1000: begin dec_e3 = 3'd7; exp_rd_code4 = 1'b0; end
                default: begin dec_e3 = 3'd0; dec_decode_err = 1'b1; end
            endcase
        end else begin
            // D-code 4b Decoding
            case (code4)
                4'b1011: begin dec_e3 = 3'd0; exp_rd_code4 = 1'b0; end
                4'b0100: begin dec_e3 = 3'd0; exp_rd_code4 = 1'b1; end
                4'b1001: begin dec_e3 = 3'd1; exp_rd_code4 = rd_mid; end
                4'b0101: begin dec_e3 = 3'd2; exp_rd_code4 = rd_mid; end
                4'b1100: begin dec_e3 = 3'd3; exp_rd_code4 = 1'b0; end
                4'b0011: begin dec_e3 = 3'd3; exp_rd_code4 = 1'b1; end
                4'b1101: begin dec_e3 = 3'd4; exp_rd_code4 = 1'b0; end
                4'b0010: begin dec_e3 = 3'd4; exp_rd_code4 = 1'b1; end
                4'b1010: begin dec_e3 = 3'd5; exp_rd_code4 = rd_mid; end
                4'b0110: begin dec_e3 = 3'd6; exp_rd_code4 = rd_mid; end
                4'b0111: begin
                    dec_e3 = 3'd7;
                    exp_rd_code4 = 1'b0;
                    if (dec_e5 != 5'd17 && dec_e5 != 5'd18 && dec_e5 != 5'd20)
                        dec_decode_err = 1'b1;
                end
                4'b1000: begin
                    dec_e3 = 3'd7;
                    exp_rd_code4 = 1'b1;
                    if (dec_e5 != 5'd17 && dec_e5 != 5'd18 && dec_e5 != 5'd20)
                        dec_decode_err = 1'b1;
                end
                4'b1110: begin
                    dec_e3 = 3'd7;
                    exp_rd_code4 = 1'b0;
                    if (dec_e5 == 5'd17 || dec_e5 == 5'd18 || dec_e5 == 5'd20)
                        dec_decode_err = 1'b1;
                end
                4'b0001: begin
                    dec_e3 = 3'd7;
                    exp_rd_code4 = 1'b1;
                    if (dec_e5 == 5'd17 || dec_e5 == 5'd18 || dec_e5 == 5'd20)
                        dec_decode_err = 1'b1;
                end
                default: begin
                    dec_e3 = 3'd0;
                    dec_decode_err = 1'b1;
                end
            endcase
        end

        // --------------------------------------------------------------------
        // Stage D: Running Disparity Check & Next RD Calculation
        // --------------------------------------------------------------------
        if (!dec_decode_err) begin
            if (exp_rd_code6 != rd_in && exp_rd_code6 != rd_mid) begin
                dec_disp_err = 1'b1;
            end
        end

        disp_val = disp_calc(din);
        if (disp_val > 0)
            next_rd = 1'b1;
        else if (disp_val < 0)
            next_rd = 1'b0;
        else
            next_rd = rd_mid;
    end

    // Sequential Output Logic (1-cycle latency)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dout       <= 8'h00;
            dout_valid <= 1'b0;
            is_k       <= 1'b0;
            decode_err <= 1'b0;
            disp_err   <= 1'b0;
            rd_out     <= 1'b0; // Initialize to RD-
        end else begin
            dout_valid <= in_valid;
            if (in_valid) begin
                dout       <= {dec_e3, dec_e5};
                is_k       <= dec_is_k;
                decode_err <= dec_decode_err;
                disp_err   <= dec_disp_err;
                if (dec_decode_err)
                    rd_out <= rd_in; // Freeze RD state on decode error
                else
                    rd_out <= next_rd; // Update RD state
            end else begin
                dout       <= 8'h00;
                is_k       <= 1'b0;
                decode_err <= 1'b0;
                disp_err   <= 1'b0;
            end
        end
    end

endmodule
