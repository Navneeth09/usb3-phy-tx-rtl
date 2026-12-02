`timescale 1ns / 1ps

module encoder_8b10b(
    input wire clk,
    input wire reset,
    input wire enable,
    input wire [7:0] data_in,      // 8-bit input data
    input wire k_in,               // K-code indicator
    output reg [9:0] data_out,     // 10-bit encoded output
    output reg valid_out
);

    reg running_disparity;  // 0 = negative, 1 = positive
    wire [4:0] data_5b;     // Lower 5 bits
    wire [2:0] data_3b;     // Upper 3 bits
    wire [5:0] code_6b;
    wire [3:0] code_4b;
    
    assign data_5b = data_in[4:0];
    assign data_3b = data_in[7:5];
    
    // 5b/6b encoding lookup
    function [5:0] encode_5b6b;
        input [4:0] data;
        input rd;
        begin
            case(data)
                5'b00000: encode_5b6b = rd ? 6'b011000 : 6'b100111;
                5'b00001: encode_5b6b = 6'b011101;
                5'b00010: encode_5b6b = 6'b101101;
                5'b00011: encode_5b6b = 6'b110001;
                5'b00100: encode_5b6b = 6'b110101;
                5'b00101: encode_5b6b = 6'b101001;
                5'b00110: encode_5b6b = 6'b011001;
                5'b00111: encode_5b6b = rd ? 6'b000111 : 6'b111000;
                // Add remaining cases as per 8b/10b standard
                default: encode_5b6b = 6'b000000;
            endcase
        end
    endfunction
    
    // 3b/4b encoding lookup
    function [3:0] encode_3b4b;
        input [2:0] data;
        input rd;
        begin
            case(data)
                3'b000: encode_3b4b = rd ? 4'b1011 : 4'b0100;
                3'b001: encode_3b4b = 4'b1001;
                3'b010: encode_3b4b = 4'b0101;
                3'b011: encode_3b4b = rd ? 4'b0011 : 4'b1100;
                3'b100: encode_3b4b = rd ? 4'b0010 : 4'b1101;
                3'b101: encode_3b4b = 4'b1010;
                3'b110: encode_3b4b = 4'b0110;
                3'b111: encode_3b4b = rd ? 4'b0001 : 4'b1110;
            endcase
        end
    endfunction
    
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            running_disparity <= 1'b0;
            data_out <= 10'b0;
            valid_out <= 1'b0;
        end
        else if (enable) begin
            // Encode 5b and 3b portions
            data_out <= {encode_3b4b(data_3b, running_disparity), 
                         encode_5b6b(data_5b, running_disparity)};
            valid_out <= 1'b1;
            
            // Update running disparity
            running_disparity <= ~running_disparity;
        end
    end

endmodule