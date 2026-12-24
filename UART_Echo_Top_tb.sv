`timescale 1ns/1ps
`include "UART_Echo_Top.sv"

module UART_Echo_test;
logic clk, rst;
logic uart_rx, uart_tx;
logic first_echo_done;

logic [7:0] data;
logic [7:0] sampled_byte;
logic [7:0] expected_byte;

localparam logic [7:0] FIRST_BYTE = 8'hA6;
localparam logic [7:0] SECOND_BYTE = 8'h35;

integer i, k, frame;

UART_Echo DUT (clk, rst, uart_rx, uart_tx);

initial begin
    $dumpfile("UART_Echo_Top.vcd");
    $dumpvars(0, UART_Echo_test);
end

initial begin
    clk = 0;
    rst = 1;
    uart_rx = 1;
    first_echo_done = 0;
end

always #5 clk = ~clk;

initial begin                                         // DRIVER
    #10 rst = 0; uart_rx = 0;
    #8680 data = FIRST_BYTE;
    for (i = 0; i < 8; i++) begin
        uart_rx = data[i];
        #8680;
    end

    uart_rx = 1;

    wait (first_echo_done);
    @(negedge clk);
    uart_rx = 0;
    #8680 data = SECOND_BYTE;
    for (i = 0; i < 8; i++) begin
        uart_rx = data[i];
        #8680;
    end

    uart_rx = 1;
end

initial begin                                         // CHECKER
    @(negedge rst);
    for (frame = 0; frame < 2; frame++) begin
        if (frame == 0) begin
            expected_byte = FIRST_BYTE;
        end
        else begin
            expected_byte = SECOND_BYTE;
        end

        @(negedge uart_tx);
        #13020;
        for (k = 0; k < 8; k++) begin
            sampled_byte[k] = uart_tx;
            #8680;
        end

        if (sampled_byte !== expected_byte) begin
            $fatal(1, "FAIL : EXPECTED %02h BUT RECEIVED %02h", expected_byte, sampled_byte);
        end

        if (uart_tx !== 1'b1) begin
            $fatal(1, "FAIL : EXPECTED STOP BIT HIGH");
        end

        $display("PASS : BYTE %02h ECHOED AT %0d ns", sampled_byte, $time);
        #4340;                                        // Finish the echoed stop bit
        if (frame == 0) begin
            first_echo_done = 1;
        end
    end

    $display("PASS : BOTH UART ECHOES VERIFIED");
    $finish;
end

initial begin
    #400000 $fatal(1, "TIMEOUT : BOTH ECHOES DID NOT COMPLETE");
end

endmodule