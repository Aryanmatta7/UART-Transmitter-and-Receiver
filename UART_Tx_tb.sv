`timescale 1ns/1ps
`include "UART_Tx.sv"

module UART_Tx_tb;

    logic clk, rst, send_req;
    logic data_done, stop_done, busy_done;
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
    data_done = 0;
    stop_done = 0;
    busy_done = 0;
end

always #5 clk = ~clk;

initial begin                                   // Input change and request while busy
    #12 rst = 0;
    #8  send_req = 1; data = 8'hFF;
    #10 send_req = 0; data = 8'h00;
    #1970 send_req = 1; data = 8'hA6;         // Will be ignored due to busy being high
    #10 send_req = 0;
    #8020 send_req = 1; data = 8'hA6;         // Will be accepted since FSM in IDLE state and busy is low
    #10 send_req = 0;
end

always @(posedge clk) begin           
    if (!rst && send_req && !busy)
        expected_byte <= data;                     //ISOLATION B/W LOADED DATA & TRANSMISSION DATA
end

initial begin                                     // STOP BIT CHECKER
    @(negedge rst);                              // Wait for reset to be released
    repeat(2) begin                            
    @(negedge tx);                              // Start timing when the start bit begins
    #9500;                                   // Wait until the middle of the stop bit
    if (tx === 1'b1) begin
        $display("tx === 1 hence PASS!");
    end else begin
        $fatal(1, "Expected stop bit high");
    end
    end
    stop_done = 1;                                 //This flag is only set when both stop bits have been transmitted intact.
end

initial begin                                      //TRANSMISSION INTEGRITY CHECKER 
    @(negedge rst);
    repeat(2) begin
    @(negedge tx);
    #1500;                                      // First data-bit midpoint
    for (i = 0; i < 8; i++) begin 
        sampled_byte[i] = tx;                    // Sample LSB first
      #1000;
    end

    if (sampled_byte === expected_byte) begin
        $display("Data received intact!\nSampled byte = %h", sampled_byte);
    end else begin
        $fatal(1, "Data corrupted : %h", sampled_byte);
    end
    end
    data_done = 1;                               //This flag is only set when both (data) bytes have been transmitted intact.
end

initial begin
    wait (data_done && stop_done && busy_done); 
    if (busy !== 1'b0) $fatal (1, "Expected Transmitter IDLE");                      //Waits for both frames to be transmitted and calls finish before the simulation time. 
    $display("Transmission succesful!\nThe Transmitter is now IDLE.");
    $finish;
end

initial begin
    repeat(2) begin
    @(negedge tx);
    #9995 $strobe("busy at %0d ns = %b", $time, busy);        // Observes return to idle
    #10 $display("busy at %0d = %b", $time, busy);
    end
    busy_done = 1;
end

initial begin
    $monitor ("time=%0d ns  send_req=%b  tx=%b  busy=%b", $time, send_req, tx, busy);
    #28000 $fatal(1, "Timed out waiting for both UART frames");                         //Catches the case where the second frame never arrives and testbench is still waiting for it till the end.
end
endmodule