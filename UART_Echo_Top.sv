`include "UART_Rx.sv"
`include "UART_Tx.sv"

module UART_Echo (
    input logic clk, rst, uart_rx,
    output logic uart_tx
);

logic [7:0] echo_data;
logic data_valid, framing_error, busy, send_req;
parameter CLKS_PER_BIT = 868;

UART_Tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) Transmitter (
    .clk      (clk),
    .rst      (rst),
    .send_req (send_req),
    .data     (echo_data),
    .tx       (uart_tx),
    .busy     (busy)
);

UART_Rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) Receiver (
    .clk           (clk),
    .rx            (uart_rx),
    .rst           (rst),
    .data_valid    (data_valid),
    .framing_error (framing_error),
    .rx_data       (echo_data)
);

assign send_req = !busy && data_valid;

endmodule