module UART_Tx (
    input  logic       clk, rst, send_req,
    input  logic [7:0] data,
    output logic       tx, busy
);

    reg [2:0] bit_index;
    reg [7:0] tx_data;
    reg [2:0] state;

   parameter integer CLKS_PER_BIT = 100;                       //CONFIGURABLE BAUD RATE
   localparam integer COUNT_WIDTH = $clog2(CLKS_PER_BIT);

   logic [COUNT_WIDTH-1:0] baud_count;

    parameter S1 = 3'd1,
              S2 = 3'd2,
              S3 = 3'd3,
              S4 = 3'd4;

    always_ff @(posedge clk) begin              //TRANSMITTER FSM
        if (rst) begin
            baud_count <= 0;
            bit_index  <= 0;
            state      <= S1;
        end else begin
            case (state)
                S1: begin  // IDLE
                    if (send_req) begin
                        tx_data <= data;
                        state   <= S2;
                    end
                end

                S2: begin  // START
                    if (baud_count == (CLKS_PER_BIT - 1)) begin
                        baud_count <= 0;
                        state      <= S3;
                    end else begin
                        baud_count <= baud_count + 1;
                    end
                end

                S3: begin  // DATA
                    if (baud_count < CLKS_PER_BIT - 1) begin
                        baud_count <= baud_count + 1;
                    end else if (bit_index < 7) begin
                        bit_index  <= bit_index + 1;
                        baud_count <= 0;
                    end else begin
                        baud_count <= 0;
                        bit_index  <= 0;
                        state      <= S4;
                    end
                end

                S4: begin  // STOP
                    if (baud_count == (CLKS_PER_BIT - 1)) begin
                        baud_count <= 0;
                        state      <= S1;
                    end else begin
                        baud_count <= baud_count + 1;
                    end
                end

                default: state <= S1;
            endcase
        end
    end

    assign busy = (state != S1);

    always_comb begin
        case (state)
            S1:      begin tx = 1'b1;               end //IDLE 
            S2:      begin tx = 1'b0;               end //START
            S3:      begin tx = tx_data[bit_index]; end //DATA
            S4:      begin tx = 1'b1;               end //STOP
            default:       tx = 1'b1;
        endcase
    end

endmodule