`timescale 1ns / 1ps

module descrambler_byte (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  data_in,
    input  wire        data_valid,
    input  wire        is_control,
    input  wire        com,
    input  wire        decode_err_in,
    input  wire        disp_err_in,
    output reg  [7:0]  data_out,
    output reg         valid_out,
    output reg         is_control_out,
    output reg         decode_err_out,
    output reg         disp_err_out
);

    reg [15:0] lfsr;
    reg [15:0] next_lfsr;
    reg [7:0]  descrambled;
    integer i;

    always @(*) begin
        next_lfsr   = lfsr;
        descrambled = data_in;

        if (data_valid && com && !is_control) begin
            for (i = 0; i < 8; i = i + 1) begin
                descrambled[i] = data_in[i] ^ next_lfsr[15];
                next_lfsr = {
                    next_lfsr[14:0],
                    next_lfsr[15] ^ next_lfsr[4] ^ next_lfsr[3] ^ next_lfsr[2]
                };
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr           <= 16'hFFFF;
            data_out       <= 8'h00;
            valid_out      <= 1'b0;
            is_control_out <= 1'b0;
            decode_err_out <= 1'b0;
            disp_err_out   <= 1'b0;
        end else begin
            valid_out      <= data_valid;
            is_control_out <= is_control;
            decode_err_out <= decode_err_in;
            disp_err_out   <= disp_err_in;
            if (data_valid) begin
                data_out <= descrambled;
                if (com && !is_control)
                    lfsr <= next_lfsr;
            end else begin
                data_out <= 8'h00;
            end
        end
    end

endmodule
