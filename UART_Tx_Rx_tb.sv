`timescale 1ns/1ps
`include "UART_Rx.sv"
`include "UART_Tx.sv"

module UART_Tx_Rx;
logic clk, rx, rst, send_req;
logic data_done, stop_done, busy_done, data_valid, framing_error;
logic [7:0] rx_data;
logic [7:0] data;

logic [7:0] sampled_byte;
logic [7:0] expected_byte;
wire logic tx, busy;

localparam integer BIT_CLKS = 868;

UART_Tx #(.CLKS_PER_BIT(BIT_CLKS)) Tx1 (clk, rst, send_req, data, tx, busy);
UART_Rx #(.CLKS_PER_BIT(BIT_CLKS)) Rx1 (clk, rx, rst, data_valid, framing_error, rx_data);

initial begin
    $dumpfile("UART_Tx_Rx.vcd");
    $dumpvars(0, UART_Tx_Rx);
end

initial begin
    clk = 0;
    rst = 1;
    data = 0;
    send_req = 0;
end

always #5 clk = ~clk;

assign rx = tx;

initial begin
    #10 rst = 0;
    #10 send_req = 1; data = 8'hA6;
    #10 send_req = 0;
    @(negedge busy);
    @(negedge clk);
    send_req = 1; data = 8'h35;
    #10 send_req = 0;
end

initial begin      
    repeat (2) begin                                          //GOOD STOP BIT CHECKER
    @(posedge data_valid);
    if (rx_data === data) begin
    $display("PASS : Stop bit high\nDATA TRANSMITTED INTACT!\ntime : %0d ns, rx_data = %h", $time, rx_data);
    end else begin 
        $fatal (1, "DATA COURUPT!!");
    end
    end
    $finish;
end

initial begin                                             // BAD STOP BIT CHECKER
    @(posedge framing_error);
    $fatal (1, "FAIL : Framing error detected");
end

initial begin
    #180000 $fatal (1, "TIMEOUT : Timed out waiting for both loopback bytes");    
end

endmodule