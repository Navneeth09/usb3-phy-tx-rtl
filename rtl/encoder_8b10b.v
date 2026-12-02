`timescale 1ns / 1ps

module encoder_8b10b (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        in_valid,
    input  wire [7:0]  din,
    input  wire        in_k,
    output reg  [9:0]  dout,
    output reg         dout_valid,
    output reg         rd_out,
    output reg         invalid_k_err
);

    reg current_rd; // 0 = RD-, 1 = RD+

    // 5b = din[4:0] (EDCBA), 3b = din[7:5] (HGF)
    wire [4:0] e5 = din[4:0];
    wire [2:0] e3 = din[7:5];

    reg [5:0] code6;
    reg [3:0] code4;
    reg       rd_mid;
    reg       next_rd;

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

    // 5b/6b Encoding
    always @(*) begin
        if (!in_k) begin
            case (e5)
                5'd0:  begin code6 = (current_rd == 0) ? 6'b100111 : 6'b011000; rd_mid = ~current_rd; end
                5'd1:  begin code6 = (current_rd == 0) ? 6'b011101 : 6'b100010; rd_mid = ~current_rd; end
                5'd2:  begin code6 = (current_rd == 0) ? 6'b101101 : 6'b010010; rd_mid = ~current_rd; end
                5'd3:  begin code6 = 6'b110001; rd_mid = current_rd; end
                5'd4:  begin code6 = (current_rd == 0) ? 6'b110101 : 6'b001010; rd_mid = ~current_rd; end
                5'd5:  begin code6 = 6'b101001; rd_mid = current_rd; end
                5'd6:  begin code6 = 6'b011001; rd_mid = current_rd; end
                5'd7:  begin code6 = (current_rd == 0) ? 6'b000111 : 6'b111000; rd_mid = current_rd; end
                5'd8:  begin code6 = (current_rd == 0) ? 6'b111001 : 6'b000110; rd_mid = ~current_rd; end
                5'd9:  begin code6 = 6'b100101; rd_mid = current_rd; end
                5'd10: begin code6 = 6'b010101; rd_mid = current_rd; end
                5'd11: begin code6 = 6'b110100; rd_mid = current_rd; end
                5'd12: begin code6 = 6'b001101; rd_mid = current_rd; end
                5'd13: begin code6 = 6'b101100; rd_mid = current_rd; end
                5'd14: begin code6 = 6'b011100; rd_mid = current_rd; end
                5'd15: begin code6 = (current_rd == 0) ? 6'b010111 : 6'b101000; rd_mid = ~current_rd; end
                5'd16: begin code6 = (current_rd == 0) ? 6'b011011 : 6'b100100; rd_mid = ~current_rd; end
                5'd17: begin code6 = 6'b100011; rd_mid = current_rd; end
                5'd18: begin code6 = 6'b010011; rd_mid = current_rd; end
                5'd19: begin code6 = 6'b110010; rd_mid = current_rd; end
                5'd20: begin code6 = 6'b001011; rd_mid = current_rd; end
                5'd21: begin code6 = 6'b101010; rd_mid = current_rd; end
                5'd22: begin code6 = 6'b011010; rd_mid = current_rd; end
                5'd23: begin code6 = (current_rd == 0) ? 6'b111010 : 6'b000101; rd_mid = ~current_rd; end
                5'd24: begin code6 = (current_rd == 0) ? 6'b110011 : 6'b001100; rd_mid = ~current_rd; end
                5'd25: begin code6 = 6'b100110; rd_mid = current_rd; end
                5'd26: begin code6 = 6'b010110; rd_mid = current_rd; end
                5'd27: begin code6 = (current_rd == 0) ? 6'b110110 : 6'b001001; rd_mid = ~current_rd; end
                5'd28: begin code6 = 6'b001110; rd_mid = current_rd; end
                5'd29: begin code6 = (current_rd == 0) ? 6'b101110 : 6'b010001; rd_mid = ~current_rd; end
                5'd30: begin code6 = (current_rd == 0) ? 6'b011110 : 6'b100001; rd_mid = ~current_rd; end
                5'd31: begin code6 = (current_rd == 0) ? 6'b101011 : 6'b010100; rd_mid = ~current_rd; end
            endcase
        end else begin
            // K-codes: K28 (5'd28), K23.7 (5'd23), K27.7 (5'd27), K29.7 (5'd29), K30.7 (5'd30)
            case (e5)
                5'd28: begin
                    code6 = (current_rd == 0) ? 6'b001111 : 6'b110000;
                    rd_mid = ~current_rd;
                end
                5'd23: begin
                    code6 = (current_rd == 0) ? 6'b111010 : 6'b000101;
                    rd_mid = ~current_rd;
                end
                5'd27: begin
                    code6 = (current_rd == 0) ? 6'b110110 : 6'b001001;
                    rd_mid = ~current_rd;
                end
                5'd29: begin
                    code6 = (current_rd == 0) ? 6'b101110 : 6'b010001;
                    rd_mid = ~current_rd;
                end
                5'd30: begin
                    code6 = (current_rd == 0) ? 6'b011110 : 6'b100001;
                    rd_mid = ~current_rd;
                end
                default: begin
                    code6 = (current_rd == 0) ? 6'b001111 : 6'b110000;
                    rd_mid = ~current_rd;
                end
            endcase
        end
    end

    // 3b/4b Encoding (uses rd_mid!)
    always @(*) begin
        if (!in_k) begin
            case (e3)
                3'd0: begin code4 = (rd_mid == 0) ? 4'b1011 : 4'b0100; end
                3'd1: begin code4 = 4'b1001; end
                3'd2: begin code4 = 4'b0101; end
                3'd3: begin code4 = (rd_mid == 0) ? 4'b1100 : 4'b0011; end
                3'd4: begin code4 = (rd_mid == 0) ? 4'b1101 : 4'b0010; end
                3'd5: begin code4 = 4'b1010; end
                3'd6: begin code4 = 4'b0110; end
                3'd7: begin
                    if ((rd_mid == 0) && (e5 == 5'd17 || e5 == 5'd18 || e5 == 5'd20))
                        code4 = 4'b0111;
                    else if ((rd_mid == 1) && (e5 == 5'd17 || e5 == 5'd18 || e5 == 5'd20))
                        code4 = 4'b1000;
                    else
                        code4 = (rd_mid == 0) ? 4'b1110 : 4'b0001;
                end
            endcase
        end else begin
            case (e3)
                3'd0: code4 = (rd_mid == 1) ? 4'b0100 : 4'b1011;
                3'd1: code4 = (rd_mid == 1) ? 4'b1001 : 4'b0110;
                3'd2: code4 = (rd_mid == 1) ? 4'b0101 : 4'b1010;
                3'd3: code4 = (rd_mid == 1) ? 4'b1100 : 4'b0011;
                3'd4: code4 = (rd_mid == 1) ? 4'b1101 : 4'b0010;
                3'd5: code4 = (rd_mid == 1) ? 4'b1010 : 4'b0101;
                3'd6: code4 = (rd_mid == 1) ? 4'b0110 : 4'b1001;
                3'd7: code4 = (rd_mid == 1) ? 4'b0111 : 4'b1000;
            endcase
        end
    end

    // Valid 8b/10b K-codes: K28.0..K28.7, K23.7, K27.7, K29.7, K30.7
    wire valid_k_code = (e5 == 5'd28) ||
                        ((e5 == 5'd23 || e5 == 5'd27 || e5 == 5'd29 || e5 == 5'd30) && (e3 == 3'd7));
    wire comb_invalid_k = in_k && !valid_k_code;

    // Next Running Disparity calculation
    wire [9:0] full_code = {code6, code4};
    integer disp_val;

    always @(*) begin
        disp_val = disp_calc(full_code);
        if (disp_val > 0)
            next_rd = 1'b1;
        else if (disp_val < 0)
            next_rd = 1'b0;
        else
            next_rd = rd_mid;
    end

    // Sequential output logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dout          <= 10'd0;
            dout_valid    <= 1'b0;
            current_rd    <= 1'b0; // Start at RD-
            rd_out        <= 1'b0;
            invalid_k_err <= 1'b0;
        end else begin
            if (in_valid) begin
                if (comb_invalid_k) begin
                    dout          <= 10'd0;
                    dout_valid    <= 1'b0;
                    invalid_k_err <= 1'b1;
                    // Hold current_rd / rd_out unchanged on invalid K-code
                end else begin
                    dout          <= full_code;
                    dout_valid    <= 1'b1;
                    current_rd    <= next_rd;
                    rd_out        <= next_rd;
                    invalid_k_err <= 1'b0;
                end
            end else begin
                dout          <= 10'd0;
                dout_valid    <= 1'b0;
                invalid_k_err <= 1'b0;
            end
        end
    end

endmodule

