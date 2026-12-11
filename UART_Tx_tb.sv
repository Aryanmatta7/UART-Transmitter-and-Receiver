`timescale 1ns/1ps
`include "UART_Tx.sv"

module UART_Tx_tb;

    logic clk, rst, send_req;
    logic [7:0] data;
    logic [7:0] sampled_byte;
    integer i;
    wire logic tx, busy;

UART_Tx DUT (clk, rst, send_req, data, tx, busy);

initial begin
    $dumpfile("UART_Tx.vcd");
    $dumpvars(0, UART_Tx_tb);
end

initial begin
    clk = 0;
    rst = 1;
    send_req = 0;
    data = 0;
end

always #5 clk = ~clk;

initial begin
    #12 rst = 0;
    #8 send_req = 1; data = 8'hFF;
    #10 send_req = 0;
    $display("tx=%b, busy=%b", tx, busy);
    #11000 $finish;
end

initial begin
    @(negedge rst);     // Wait for reset to be released
    @(negedge tx);      // Start timing when the start bit begins
    #9500;            // Wait until the middle of the stop bit
    if (tx === 1'b1) begin
        $display("tx === 1 hence PASS!");
    end else begin
        $error("Expected stop bit high");
    end
    // $display("Stop-bit sample: tx=%b", tx);
end

initial begin
    @(negedge tx);
    #1500
    for (i = 0; i < 8; i++) begin 
        sampled_byte[i] = tx;
      #1000;
    end

    if (sampled_byte === data) begin
        $display("Data received intact!");
    end else begin
        $error("Data corrupted : %h", sampled_byte);
    end
end
endmodule