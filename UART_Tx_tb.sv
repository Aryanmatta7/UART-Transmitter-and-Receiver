`timescale 1ns/1ps
`include "UART_Tx.sv"

module UART_Tx_tb;

    logic clk, rst, send_req;
    logic [7:0] data;
    logic [7:0] sampled_byte;
    logic [7:0] expected_byte;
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

initial begin                                   // Input change and request while busy
    #12 rst = 0;
    #8  send_req = 1; data = 8'hFF;
    #10 send_req = 0; data = 8'h00;
    #1970 send_req = 1; data = 8'hA6;
    #10 send_req = 0;
end

always @(posedge clk) begin           
    if (!rst && send_req && !busy)
        expected_byte <= data;       //ISOLATION B/W LOADED DATA & TRANSMISSION DATA
end

initial begin                               // STOP BIT CHECKER
    @(negedge rst);                        // Wait for reset to be released
    @(negedge tx);                        // Start timing when the start bit begins
    #9500;                             // Wait until the middle of the stop bit
    if (tx === 1'b1) begin
        $display("tx === 1 hence PASS!");
    end else begin
        $error("Expected stop bit high");
    end
end

initial begin                                      //TRANSMISSION INTEGRITY CHECKER 
    @(negedge rst);
    @(negedge tx);
    #1500;                                      // First data-bit midpoint
    for (i = 0; i < 8; i++) begin 
        sampled_byte[i] = tx;                    // Sample LSB first
      #1000;
    end

    if (sampled_byte === expected_byte) begin
        $display("Data received intact!\nSampled byte = %h", sampled_byte);
    end else begin
        $error("Data corrupted : %h", sampled_byte);
    end

    #500 $strobe("busy at %0d ns = %b", $time, busy);        // Observe return to idle
    #1100 $display("busy at %0d = %b", $time, busy);
end

initial begin
    $monitor("time=%0d ns  send_req=%b  tx=%b  busy=%b", $time, send_req, tx, busy);
    #12000 $finish;
end
endmodule