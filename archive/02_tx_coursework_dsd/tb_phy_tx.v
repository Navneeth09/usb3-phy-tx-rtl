`timescale 1ns/1ps
module tb_phy_tx;

    reg         clk;
    reg         rst_n;
    reg  [7:0]  data_in;
    reg         data_valid;
    reg         is_control;
    reg         com;

    wire [7:0]  scrambled_byte;
    wire        scrambled_valid;
    wire [9:0]  encoded_symbol;
    wire        encoded_valid;
    wire        rd_out;

    // DUT
    phy_tx_top uut (
        .clk            (clk),
        .rst_n          (rst_n),
        .data_in        (data_in),
        .data_valid     (data_valid),
        .is_control     (is_control),
        .com            (com),
        .scrambled_byte (scrambled_byte),
        .scrambled_valid(scrambled_valid),
        .encoded_symbol (encoded_symbol),
        .encoded_valid  (encoded_valid),
        .rd_out         (rd_out)
    );

    // Clock: 100 MHz
    initial clk = 0;
    always #5 clk = ~clk;

    // Send one byte into the pipeline
    task send_byte(input [7:0] b, input k_flag);
        begin
            // Set inputs first so they are stable before the clock edge
            data_in    = b;
            is_control = k_flag;
            data_valid = 1;

            // One rising edge with valid=1
            @(posedge clk);

            // De-assert valid afterwards
            data_valid = 0;
            is_control = 0;

            // Optional gap between bytes
            repeat (3) @(posedge clk);
        end
    endtask

    // Simple monitor: show data_in and scrambled when scrambler output is valid
    reg [7:0] din_sample;
    always @(posedge clk) begin
        // capture the input byte on its valid cycle
        if (data_valid)
            din_sample <= data_in;

        // one cycle later scrambled_byte holds the corresponding output
        if (scrambled_valid)
            $display("[%0t] data_in=%02h  scrambled=%02h",
                     $time, din_sample, scrambled_byte);
    end

    initial begin
        // reset
        rst_n       = 0;
        data_in     = 8'h00;
        data_valid  = 0;
        is_control  = 0;
        com         = 1;      // enable scrambler
        #100;
        rst_n = 1;
        #20;

        // 1) Scrambler check: repeated 0x00
        // Paper sequence: FF, 17, C0, 14, B2, E7 ...
        send_byte(8'h00, 1'b0); // expect FF
        send_byte(8'h00, 1'b0); // expect 17
        send_byte(8'h00, 1'b0); // expect C0
        send_byte(8'h00, 1'b0); // expect 14
        send_byte(8'h00, 1'b0); // expect B2
        send_byte(8'h00, 1'b0); // expect E7

        // 2) Encoder example from paper: 0x3F (00111111)
        send_byte(8'h3F, 1'b0);

        // 3) K28.5 (0xBC) as control symbol (not from paper, but good extra test)
        send_byte(8'hBC, 1'b1);

        // 4) Some random bytes
        send_byte(8'hA5, 1'b0);
        send_byte(8'h5A, 1'b0);

        #200;
        $stop;
    end

endmodule
