`timescale 1ns/1ps
`include "UART_Rx.sv"

module UART_Rx_tb;
logic clk, rx, rst;
logic data_valid, framing_error;
logic [7:0] rx_data;
logic [7:0] data;
integer i;

UART_Rx DUT (clk, rx, rst, data_valid, framing_error, rx_data);

initial begin
    $dumpfile ("UART_Rx.vcd");
    $dumpvars (0, UART_Rx_tb);
    $monitor ("time = %0d ns, rst = %b, rx = %b", $time, rst, rx);
end

initial begin
    clk = 0;
    rst = 1;
    rx = 1;
end

always #5 clk = ~clk;

initial begin
    data = 8'hA6;                                          // DATA STIMULUS (ACTING TRANSMITTER) BLOCK
    #10 rst = 0;
    #10 rx = 0;
    #200 rx = 1;
    #1000 rx = 0; 
    #1000;

    for (i = 0; i < 8; i++) begin 
        rx = data[i];
        #1000;
    end

    rx = 1;
end 

initial begin                                             // BAD STOP BIT CHECKER
    @(posedge framing_error);
    $fatal (1, "FAIL : Framing error detected");
    //   if (data_valid === 1'b0) begin
    //       $display ("PASS: bad stop bit detected");
    //       $finish;
    //       end else begin 
    //           $fatal (1, "stop bit high");
    //  end
end

initial begin                                                //GOOD STOP BIT CHECKER
    @(posedge data_valid);
    if (rx_data === data) begin
    $display("PASS : Stop bit high\nDATA TRANSMITTED INTACT!\ntime : %0d ns, rx_data = %h", $time, rx_data);
    $finish;
    end else begin 
        $fatal (1, "DATA COURUPT!!");
    end
end

initial begin
    #11225 $fatal (1, "TIMEOUT : Neither flag was raised");
end

endmodule