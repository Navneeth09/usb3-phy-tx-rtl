`timescale 1ns / 1ps

module scrambler_byte (
    input  wire        clk,
    input  wire        rst_n,        // active low reset
    input  wire [7:0]  data_in,
    input  wire        data_valid,
    input  wire        is_control,   // K-code/SKP -> no scramble
    input  wire        com,          // enables LFSR
    output reg  [7:0]  data_out
);

    reg [15:0] lfsr;
    reg [15:0] next_lfsr;
    reg [7:0]  scrambled;
    integer i;

    always @(*) begin
        next_lfsr = lfsr;
        scrambled = 8'h00;

        // only scramble data (not K-codes)
        if (data_valid && com && !is_control) begin
            for (i = 0; i < 8; i = i + 1) begin
                // scramble bit i using current MSB
                scrambled[i] = data_in[i] ^ next_lfsr[15];

                // compute feedback for shift
                next_lfsr = { next_lfsr[14:0],
                              next_lfsr[15] ^ next_lfsr[4] ^ next_lfsr[3] ^ next_lfsr[2] };
            end
        end else begin
            scrambled = data_in;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr     <= 16'hFFFF;
            data_out <= 8'h00;
        end else begin
            if (data_valid && com) begin
                data_out <= scrambled;   // latch scrambled byte
                lfsr     <= next_lfsr;   // update fully shifted LFSR
            end
        end
    end

endmodule