`timescale 1ns / 1ps

module encoder_8b10b (
    input  wire        clk,
    input  wire        rst_n,      // active low
    input  wire        in_valid,   // input byte valid (one clock)
    input  wire [7:0]  din,        // input data byte
    input  wire        in_k,       // 1 => K-code/control symbol
    output reg  [9:0]  dout,       // 10-bit encoded output
    output reg         dout_valid,
    output reg         rd_out      // current running disparity (0 = RD-, 1 = RD+)
);

    // split input byte
    wire [4:0] five = din[7:3];
    wire [2:0] three = din[2:0];

    // tables outputs
    reg [5:0] code6_pos, code6_neg; 
    reg [3:0] code4_pos, code4_neg; // 3->4 codes for RD+ and RD-
    reg       disp6_pos, disp6_neg; 
    reg       disp4_pos, disp4_neg; // +1 if code4 has positive disparity

    reg current_rd; 
    task table_5b6b(input [4:0] d5,
                    output [5:0] cpos, output [5:0] cneg,
                    output       dpos, output       dneg);
        begin
            cpos = 6'b000000;
            cneg = 6'b000000;
            dpos = 1'b0;
            dneg = 1'b0;
            case (d5)
                
                5'b00000: begin cpos=6'b100111; cneg=6'b011000; dpos=1; dneg=0; end // D.0
                5'b00001: begin cpos=6'b011101; cneg=6'b100010; dpos=1; dneg=0; end // D.1
                5'b00010: begin cpos=6'b101101; cneg=6'b010010; dpos=1; dneg=0; end // D.2
                5'b00011: begin cpos=6'b011001; cneg=6'b100110; dpos=0; dneg=1; end // D.3
                5'b00100: begin cpos=6'b110101; cneg=6'b001010; dpos=1; dneg=0; end // D.4
                5'b00101: begin cpos=6'b101001; cneg=6'b010110; dpos=0; dneg=1; end // D.5
                5'b00110: begin cpos=6'b011101; cneg=6'b100010; dpos=1; dneg=0; end // D.6 (repeat mapping allowed)
                5'b00111: begin cpos=6'b010011; cneg=6'b101100; dpos=0; dneg=1; end // D.7
                5'b01000: begin cpos=6'b110011; cneg=6'b001100; dpos=0; dneg=1; end // D.8
                5'b01001: begin cpos=6'b100101; cneg=6'b011010; dpos=1; dneg=0; end // D.9
                5'b01010: begin cpos=6'b010101; cneg=6'b101010; dpos=0; dneg=1; end // D.10
                5'b01011: begin cpos=6'b110001; cneg=6'b001110; dpos=0; dneg=1; end // D.11
                5'b01100: begin cpos=6'b101011; cneg=6'b010100; dpos=1; dneg=0; end // D.12
                5'b01101: begin cpos=6'b011011; cneg=6'b100100; dpos=0; dneg=1; end // D.13
                5'b01110: begin cpos=6'b111001; cneg=6'b000110; dpos=0; dneg=1; end // D.14
                5'b01111: begin cpos=6'b110100; cneg=6'b001011; dpos=0; dneg=1; end // D.15
                5'b10000: begin cpos=6'b101111; cneg=6'b010000; dpos=1; dneg=0; end // D.16
                5'b10001: begin cpos=6'b100011; cneg=6'b011100; dpos=0; dneg=1; end // D.17
                5'b10010: begin cpos=6'b010011; cneg=6'b101100; dpos=0; dneg=1; end // D.18
                5'b10011: begin cpos=6'b110111; cneg=6'b001000; dpos=1; dneg=0; end // D.19
                5'b10100: begin cpos=6'b110101; cneg=6'b001010; dpos=1; dneg=0; end // D.20
                5'b10101: begin cpos=6'b101001; cneg=6'b010110; dpos=0; dneg=1; end // D.21
                5'b10110: begin cpos=6'b011101; cneg=6'b100010; dpos=1; dneg=0; end // D.22
                5'b10111: begin cpos=6'b010111; cneg=6'b101000; dpos=0; dneg=1; end // D.23
                5'b11000: begin cpos=6'b111011; cneg=6'b000100; dpos=1; dneg=0; end // D.24
                5'b11001: begin cpos=6'b100111; cneg=6'b011000; dpos=1; dneg=0; end // D.25
                5'b11010: begin cpos=6'b010111; cneg=6'b101000; dpos=0; dneg=1; end // D.26
                5'b11011: begin cpos=6'b110011; cneg=6'b001100; dpos=0; dneg=1; end // D.27
                5'b11100: begin cpos=6'b101011; cneg=6'b010100; dpos=1; dneg=0; end // D.28
                5'b11101: begin cpos=6'b011011; cneg=6'b100100; dpos=0; dneg=1; end // D.29
                5'b11110: begin cpos=6'b111001; cneg=6'b000110; dpos=0; dneg=1; end // D.30
                5'b11111: begin cpos=6'b011111; cneg=6'b100000; dpos=0; dneg=1; end // D.31
                default: begin cpos=6'b000000; cneg=6'b000000; dpos=0; dneg=0; end
            endcase
        end
    endtask

    task table_3b4b(input [2:0] d3,
                   output [3:0] cpos, output [3:0] cneg,
                   output       dpos, output       dneg);
        begin
            cpos = 4'b0000; cneg = 4'b0000; dpos = 1'b0; dneg = 1'b0;
            case (d3)
                3'b000: begin cpos=4'b1011; cneg=4'b0100; dpos=1; dneg=0; end // x.0
                3'b001: begin cpos=4'b1001; cneg=4'b0110; dpos=1; dneg=0; end // x.1
                3'b010: begin cpos=4'b0101; cneg=4'b1010; dpos=0; dneg=1; end // x.2
                3'b011: begin cpos=4'b1100; cneg=4'b0011; dpos=0; dneg=1; end // x.3
                3'b100: begin cpos=4'b1101; cneg=4'b0010; dpos=1; dneg=0; end // x.4
                3'b101: begin cpos=4'b1010; cneg=4'b0101; dpos=0; dneg=1; end // x.5
                3'b110: begin cpos=4'b0110; cneg=4'b1001; dpos=0; dneg=1; end // x.6
                3'b111: begin cpos=4'b1110; cneg=4'b0001; dpos=1; dneg=0; end // x.7
                default: begin cpos=4'b0000; cneg=4'b0000; dpos=0; dneg=0; end
            endcase
        end
    endtask

    // -------------------------------------------------------
    // compute net disparity (#ones - #zeros) for 6-bit and 4-bit pieces
    // -------------------------------------------------------
    function integer disp6_val;
        input [5:0] c;
        integer ones;
        integer i;
        begin
            ones = 0;
            for (i = 0; i < 6; i = i + 1) ones = ones + c[i];
            disp6_val = ones - (6 - ones); // range -6..+6
        end
    endfunction

    function integer disp4_val;
        input [3:0] c;
        integer ones;
        integer i;
        begin
            ones = 0;
            for (i = 0; i < 4; i = i + 1) ones = ones + c[i];
            disp4_val = ones - (4 - ones); // range -4..+4
        end
    endfunction

    // compute net disparity for the final 10-bit code
    function integer disp10_val;
        input [9:0] c10;
        integer ones;
        integer i;
        begin
            ones = 0;
            for (i = 0; i < 10; i = i + 1) ones = ones + c10[i];
            disp10_val = ones - (10 - ones); // range -10..+10
        end
    endfunction

    // -------------------------------------------------------
    // K-code handling (K28.5 as a common sync symbol)
    // K28.5 classical 8-bit representation: 1111_0100? (common byte value is 0xBC)
    // Standard: K28.5 is 5b=11100 (28), 3b=101 (5) -> din = 8'b10111100 (0xBC)
    // We'll detect din==8'hBC when in_k==1 and emit K28.5 code with RD-aware mapping.
    // -------------------------------------------------------

    // K28.5 5b part is 11100 (28). For K28.* entries the 6b part is usually 001111 or 110000 etc.
    // We'll use the well-known K.28.5 10-bit encodings:
    //   K28.5 RD- : 10'b0011111010  (commonly used negative disparity form)
    //   K28.5 RD+ : 10'b1100000101  (positive disparity alternative)
    // (These are common textbook encodings; using them here.)
    localparam [9:0] K28_5_RD_NEG = 10'b0011_1110_10; // net -2
    localparam [9:0] K28_5_RD_POS = 10'b1100_0001_01; // net +2

    // internal chosen codes
    reg [9:0] chosen_code;
    integer net_disp;

    // lookup and select
    always @(*) begin
        // default outputs
        code6_pos = 6'd0; code6_neg = 6'd0;
        code4_pos = 4'd0; code4_neg = 4'd0;
        disp6_pos = 1'b0; disp6_neg = 1'b0;
        disp4_pos = 1'b0; disp4_neg = 1'b0;
        chosen_code = 10'd0;

        // obtain 5->6 and 3->4 candidates
        table_5b6b(five, code6_pos, code6_neg, disp6_pos, disp6_neg);
        table_3b4b(three, code4_pos, code4_neg, disp4_pos, disp4_neg);

        // default combine (will be overridden for K-codes)
        // Choose by current RD: if current RD is 0 (negative), prefer code that reduces disparity -> choose pos candidate (which typically has + disparity)
        // If current RD is 1 (positive), prefer code that reduces disparity -> choose neg candidate.
        if (!in_k) begin
            if (current_rd == 1'b0) begin
                // RD negative -> pick candidate with + disparity when available (code6_pos/code4_pos)
                chosen_code = {code6_pos, code4_pos};
            end else begin
                // RD positive -> pick candidate with - disparity -> use neg variants
                chosen_code = {code6_neg, code4_neg};
            end
        end else begin
            // K-code handling (only K28.5 fully supported)
            if (din == 8'hBC) begin
                // K28.5: pick the form that reduces the current RD
                if (current_rd == 1'b0) chosen_code = K28_5_RD_POS; // bring RD up (make +)
                else chosen_code = K28_5_RD_NEG; // bring RD down (make -)
            end else begin
                // Fallback: treat as data (not ideal). Use data encoding
                if (current_rd == 1'b0) chosen_code = {code6_pos, code4_pos};
                else chosen_code = {code6_neg, code4_neg};
            end
        end
    end

    // state update and output register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dout <= 10'd0;
            dout_valid <= 1'b0;
            current_rd <= 1'b0; // start with RD negative convention (you can change)
            rd_out <= 1'b0;
        end else begin
            if (in_valid) begin
                dout <= chosen_code;
                dout_valid <= 1'b1;
                net_disp = disp10_val(chosen_code);
                if (net_disp > 0) current_rd <= 1'b1;
                else if (net_disp < 0) current_rd <= 1'b0;
                else current_rd <= current_rd; // zero disparity -> keep previous RD
                rd_out <= current_rd;
            end else begin
                dout_valid <= 1'b0;
            end
        end
    end

endmodule