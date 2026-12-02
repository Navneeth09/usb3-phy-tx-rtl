`timescale 1ns / 1ps

module tb_scrambler_clean;

    // DUT signals
    reg         clk;
    reg         rst_n;
    reg  [7:0]  data_in;
    reg         data_valid;
    reg         is_control;
    reg         com;
    wire [7:0]  data_out;

    // instantiate scrambler
    scrambler_byte uut (
        .clk        (clk),
        .rst_n      (rst_n),
        .data_in    (data_in),
        .data_valid (data_valid),
        .is_control (is_control),
        .com        (com),
        .data_out   (data_out)
    );

    // Clock: 100 MHz -> period 10 ns
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // Optional waveform dump (works in many simulators)
    initial begin
        $dumpfile("tb_scrambler_clean.vcd");
        $dumpvars(0, tb_scrambler_clean);
    end

    // simple send task (stable inputs before rising edge)
    task send_byte(input [7:0] b, input k_flag);
        begin
            // drive inputs stable before clock
            data_in    = b;
            is_control = k_flag;
            data_valid = 1'b1;

            // wait for rising edge where DUT latches output
            @(posedge clk);

            // small delta so data_out has been updated
            #1;
            // print one compact line like your example:
            // [time] data_in=xx  scrambled=yy
            $display("[%0t] data_in=%02h  scrambled=%02h", $time, b, data_out);

            // de-assert valid and control
            data_valid = 1'b0;
            is_control = 1'b0;

            // small gap between bytes (change as desired)
            repeat (3) @(posedge clk);
        end
    endtask

    // reset + stimulus
    initial begin
        // init signals
        rst_n = 1'b0;
        data_in = 8'h00;
        data_valid = 1'b0;
        is_control = 1'b0;
        com = 1'b1; // enable LFSR by default (set 0 when you want bypass)

        // hold reset for a bit
        #100;
        rst_n = 1'b1;
        #20;

        // Example sequence (matches style you gave)
        // you can change/order bytes as you like
        send_byte(8'hxx, 1'b0); // use ascii 'xx' if you want show unknown - replace if simulator rejects literal
        // NOTE: Verilog doesn't accept 8'hxx, use 8'h00 as placeholder; if you want "unknown" use 8'bx but displays differ.
        // Use these real bytes instead (recommended):
        send_byte(8'h00, 1'b0);
        send_byte(8'h00, 1'b0);
        send_byte(8'h00, 1'b0);
        send_byte(8'h00, 1'b0);
        send_byte(8'h00, 1'b0);
        send_byte(8'h3F, 1'b0);
        send_byte(8'hBC, 1'b1); // K-code (control) should bypass scrambler
        send_byte(8'hA5, 1'b0);
        send_byte(8'h5A, 1'b0);

        // finish
        #200;
        $stop;
    end

endmodule
