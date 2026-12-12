# UART Transmitter and Receiver in SystemVerilog

**Status: In progress.** The transmitter (TX) is implemented in SystemVerilog and simulated with a self-checking testbench. Receiver (RX) development, end-to-end verification, and FPGA implementation are the next milestones.

**Final goal:** Build an 8N1 UART transceiver, verify both directions with self-checking SystemVerilog testbenches, and synthesize and implement the design in AMD Vivado for the SP7-MINI Spartan-7 FPGA board. The hardware demonstration will echo a byte from a PC serial terminal: FPGA RX receives the byte, FPGA TX sends it back, and the terminal displays the returned character with local echo disabled.

## Transmitter

The four-state FSM moves through **IDLE → START → DATA → STOP**. On a rising clock edge with reset inactive, the transmitter accepts `data[7:0]` when `send_req` is high and `busy` is low. It stores the byte internally so the input can change while the frame is being sent.

- **Frame format:** One low start bit, eight data bits sent least significant bit first, no parity, and one high stop bit. The line stays high in idle.
- **Timing:** The current RTL holds each bit for 100 clock cycles. With the testbench’s 100 MHz clock, that gives 1 µs per bit (1 Mbaud) and 10 µs per frame.
- **Request handling:** `busy` stays high through the stop bit. A request pulsed entirely while busy is ignored.

## What the testbench checks

The testbench requests `8'hFF`, changes the input to `8'h00` after acceptance, then pulses a second request for `8'hA6` during transmission. It saves the expected byte on the acceptance edge and independently reconstructs the transmitted byte by sampling the serial wire at the center of each data bit. It checks the reconstructed byte against the saved value and checks that the stop bit is high.

In the committed waveform, the first frame starts at **25 ns**, the stop-bit sample is high at **9525 ns**, and `busy` falls at **10025 ns**. The reconstructed byte is `8'hFF`.

## Run the simulation

From the repository root, with Icarus Verilog and GTKWave installed:

```powershell
iverilog -g2012 -s UART_Tx_tb -o UART_Tx_tb.vvp UART_Tx_tb.sv
vvp UART_Tx_tb.vvp
gtkwave UART_Tx.vcd
```

The testbench includes the transmitter source. In GTKWave, compare `data`, `expected_byte`, and `sampled_byte` alongside `send_req`, `tx`, and `busy` to follow a request from acceptance through transmission.

## Milestones

- [x] **Implement TX RTL** with byte capture, bit timing, frame generation, and busy signaling.
- [x] **Simulate a directed TX test** with automatic byte and stop-bit checks while the input changes and a second request arrives during transmission.
- [ ] **Extend TX verification** to consecutive accepted frames and mixed-bit bytes that expose bit-order errors.
- [ ] **Build RX RTL** with input synchronization, start-bit validation, midpoint sampling, byte reconstruction, a data-valid indication, and framing-error detection.
- [ ] **Verify RX and the complete transceiver** with a self-checking RX testbench and TX-to-RX loopback. Exercise valid frames, consecutive bytes, and an invalid stop bit.
- [ ] **Run on Spartan-7 hardware**: select the baud rate for the board clock, add clock and pin constraints, run Vivado synthesis and implementation, check timing, generate the bitstream, and demonstrate the PC-to-FPGA echo.

## Repository files

| File | Purpose |
| --- | --- |
| [UART_Tx.sv](UART_Tx.sv) | Transmitter RTL |
| [UART_Tx_tb.sv](UART_Tx_tb.sv) | Stimulus, serial sampling, and self-checking comparisons |
| [UART_Tx.vcd](UART_Tx.vcd) | Recorded simulation waveform |
| `UART_Tx_tb.vvp`, `UART_Tx.svvp` | Generated Icarus simulation files |
