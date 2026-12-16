module UART_Rx (
input  logic clk, rx, rst,
output logic data_valid, framing_error,
output logic [7:0] rx_data
);

reg [2:0] bit_index, state;
reg rx_meta, rx_sync;

parameter integer CLKS_PER_BIT = 100;                     //CONFIGURABLE BAUD RATE
localparam integer COUNT_WIDTH = $clog2(CLKS_PER_BIT);

logic [COUNT_WIDTH-1:0] baud_count;

parameter S1 = 3'd1,
          S2 = 3'd2,
          S3 = 3'd3,
          S4 = 3'd4;

always_ff @(posedge clk) begin                     //RECEIVER FSM
    data_valid <= 1'b0;
    framing_error <= 1'b0;

    if (rst) begin 
       rx_data <= 8'h00;
       bit_index <= 0;
       baud_count <= 0;
       state <= S1; 
    end else begin 
    case (state) 
       S1 : if (!rx_sync) begin
              rx_data <= 8'h00;                                // IDLE
              bit_index <= 0;    
              baud_count <= 0;                                           
              state <= S2;
            end
       S2 : if (baud_count == ((CLKS_PER_BIT / 2) - 1)) begin                   //START_CHECKER
                baud_count <= 0;
                  if (!rx_sync) state <= S3;
                  else state <= S1; 
            end else begin 
                baud_count <= baud_count + 1;
            end
       S3 : begin                                          //DATA BYTE SAMPLER
              if (baud_count == (CLKS_PER_BIT - 1)) begin 
                  rx_data[bit_index] <= rx_sync;
                    if (bit_index == 7) begin 
                        bit_index <= 0;
                        baud_count <= 0;
                        state <= S4;
                    end else begin 
                        bit_index <= bit_index + 1;
                        baud_count <= 0; 
                    end
              end else begin 
                  baud_count <= baud_count + 1;
              end
            end
       S4 : begin
            if (baud_count == (CLKS_PER_BIT - 1)) begin              //STOP BIT CHECKER
               if (rx_sync) begin 
                  data_valid <= 1'b1;
                  state <= S1;
               end else begin 
                   framing_error <= 1'b1;
                   state <= S1;
               end
               end else begin 
                   baud_count <= baud_count + 1;
               end
            end
endcase
end
end

always_ff @(posedge clk) begin         //TWO FLIP FLOP SYNCHRONIZER
    if (rst) begin 
       rx_meta <= 1'b1;
       rx_sync <= 1'b1;
    end else begin     
        rx_meta <= rx;
        rx_sync <= rx_meta;
    end
end
endmodule