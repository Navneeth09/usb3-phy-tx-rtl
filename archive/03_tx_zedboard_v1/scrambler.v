`timescale 1ns / 1ps
module scrambler(
    input wire clk,
    input wire reset,
    input wire enable,
    input wire [7:0] data_in,
    input wire is_k_code,        // K-codes are not scrambled
    output reg [7:0] data_out
);

    // LFSR register (16-bit) - Polynomial: X^16 + X^5 + X^4 + X^3 + 1
    reg [15:0] lfsr;
    wire [7:0] scrambled_data;
    
    // XOR data with LFSR bits
    assign scrambled_data[0] = data_in[0] ^ lfsr[15] ^ lfsr[4];
    assign scrambled_data[1] = data_in[1] ^ lfsr[14] ^ lfsr[3];
    assign scrambled_data[2] = data_in[2] ^ lfsr[13] ^ lfsr[2];
    assign scrambled_data[3] = data_in[3] ^ lfsr[12] ^ lfsr[1];
    assign scrambled_data[4] = data_in[4] ^ lfsr[11] ^ lfsr[0];
    assign scrambled_data[5] = data_in[5] ^ lfsr[10] ^ lfsr[15] ^ lfsr[4];
    assign scrambled_data[6] = data_in[6] ^ lfsr[9] ^ lfsr[14] ^ lfsr[3];
    assign scrambled_data[7] = data_in[7] ^ lfsr[8] ^ lfsr[13] ^ lfsr[2];
    
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            lfsr <= 16'hFFFF;  // Initialize LFSR to FFFFh
            data_out <= 8'h00;
        end
        else if (enable) begin
            if (is_k_code) begin
                // K-codes pass through without scrambling
                data_out <= data_in;
            end
            else begin
                // D-codes are scrambled
                data_out <= scrambled_data;
                // Update LFSR - shift by 8 positions
                lfsr <= {lfsr[7:0], scrambled_data};
            end
        end
    end

endmodule
