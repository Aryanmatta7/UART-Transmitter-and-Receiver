# UART Transmitter and Receiver in SystemVerilog

An **8N1 UART** built from a transmitter (TX) and a receiver (RX), with self-checking SystemVerilog testbenches. Both modules use configurable bit timing. The receiver synchronizes the serial input, checks the start and stop bits, and delivers the received byte with a `data_valid` pulse. The `UART_Echo` wrapper sends each received byte back over the serial output when TX is idle.

**Current status** · TX-to-RX loopback passed at **100 and 868 clocks per bit**. The two-byte serial echo passed at **868 clocks per bit**, approximately **115200 baud** with the 100 MHz simulation clock. The final milestone is hardware validation on the **SP7-MINI Spartan-7 FPGA** using Vivado and a PC terminal.

## How a UART frame works

8N1 means **8 data bits, no parity, and 1 stop bit**. The line sits high between frames. The transmitter pulls it low to start a frame, sends the byte least significant bit first, and drives it high for the stop bit.

| Part of the frame | Value on the serial line | Duration |
| --- | --- | ---: |
| Idle | `1` | Until a frame starts |
| Start | `0` | 1 bit period |
| Data | `data[0]` through `data[7]` | 8 bit periods |
| Stop | `1` | 1 bit period |

For `8'hA6` (`1010_0110` in binary), the order on the wire is **start `0` → data `0 1 1 0 0 1 0 1` → stop `1`**. The start bit and the first data bit are both low, so there is no transition between them. The receiver uses its counter to decide when to sample each bit.

## Design overview

The loopback testbench gives TX and RX the same clock and reset, drives the transmitter with a byte and a request, and feeds the serial output into the receiver. The checker compares the received byte with the expected byte when RX raises `data_valid`.

```mermaid
flowchart LR
    driver[Stimulus driver] -->|data and send_req| tx[TX serializer]
    tx -->|busy| driver
    tx -->|serial line| sync[Two-flop synchronizer]
    sync -->|rx_sync| rx[RX sampler]
    rx -->|rx_data, data_valid, framing_error| check[Test checker]
    driver -.->|Expected byte| check
```

### Transmitter

On a rising clock edge in `IDLE`, a high `send_req` captures `data[7:0]` into an internal register. TX uses that captured byte for the entire frame, so the input bus can change after acceptance. `busy` stays high from the start bit through the end of the stop bit. A request pulsed entirely while `busy` is high is ignored.

```mermaid
stateDiagram-v2
    state "Idle" as TX_IDLE
    state "Start bit" as TX_START
    state "Data bits" as TX_DATA
    state "Stop bit" as TX_STOP
    [*] --> TX_IDLE
    TX_IDLE --> TX_START: Accept request and capture byte
    TX_START --> TX_DATA: After one bit period
    TX_DATA --> TX_STOP: After eight data bits
    TX_STOP --> TX_IDLE: After one stop-bit period
```

### Receiver

After seeing `rx_sync` low in `IDLE`, RX waits half a bit period and checks the line again. A high level at that point cancels the candidate start. If it is still low, RX samples the eight data bits one bit period apart and then samples the stop bit. A high stop bit produces a one-clock `data_valid` pulse. A low stop bit produces a one-clock `framing_error` pulse and leaves `data_valid` low. Use `data_valid` to decide when to read `rx_data`, because the register fills one bit at a time.

```mermaid
stateDiagram-v2
    state "Idle" as RX_IDLE
    state "Check start" as RX_START
    state "Sample data" as RX_DATA
    state "Check stop" as RX_STOP
    [*] --> RX_IDLE
    RX_IDLE --> RX_START: Synchronized input is low
    RX_START --> RX_IDLE: Input is high at midpoint
    RX_START --> RX_DATA: Input is low at midpoint
    RX_DATA --> RX_STOP: Eighth data bit sampled
    RX_STOP --> RX_IDLE: Sample stop and pulse valid or error
```

#### Two-flop synchronizer

The incoming UART signal can change at any time. If it changes very close to a rising edge of the FPGA clock, the first flip-flop can take longer than usual to settle to `0` or `1`. This is called **metastability**.

A **two-flop synchronizer** is two flip-flops connected in series and driven by the same clock. On each rising edge, the first flip-flop (`rx_meta`) samples the UART pin, and the second (`rx_sync`) samples the previous value of `rx_meta`. This gives the first flip-flop about one clock cycle to settle and reduces the chance of an unstable value reaching the receiver.

```mermaid
flowchart LR
    pin["UART RX pin (rx)"] --> first["First flip-flop (rx_meta)"]
    first --> second["Second flip-flop (rx_sync)"]
    second --> fsm["Receiver state machine"]
    clk["FPGA clock (clk)"] -.-> first
    clk -.-> second
```

The receiver state machine reads only `rx_sync` for the start, data, and stop bits. It starts measuring bit timing when it sees the start bit on `rx_sync`. Both flip-flops reset to `1`, which matches the UART line’s idle level.

### Configurable bit timing

Both modules default to `CLKS_PER_BIT = 100`. The loopback testbench passes the same `BIT_CLKS` value to both instances. For a target baud rate, choose the nearest whole number to `clock frequency / baud rate`. The values below use the **100 MHz simulation clock**.

| `CLKS_PER_BIT` | Approximate baud | Bit period | Counter width |
| ---: | ---: | ---: | ---: |
| 100 | 1,000,000 | 1.00 µs | 7 bits |
| 868 | 115,200 | 8.68 µs | 10 bits |

The width comes from `$clog2(CLKS_PER_BIT)`. Since the counter starts at zero, the full-bit comparison is `CLKS_PER_BIT - 1` and the RX start midpoint comparison is `(CLKS_PER_BIT / 2) - 1`. At 868 clocks per bit, those thresholds are `867` and `433`.

At 100 clocks per bit, RX checks the start bit **50 clocks** after detecting the synchronized low level, samples data bit 0 at **150 clocks**, and checks the stop bit at **950 clocks**.

The shared-clock loopback also showed the synchronizer’s effect on latency. At 100 clocks per bit, adding the synchronizer moved the first `data_valid` pulse from **9535 ns** to **9555 ns**, a difference of two clock cycles.

### Serial echo

`UART_Echo` exposes `clk`, `rst`, `uart_rx`, and `uart_tx`. The PC sends serial bits into `uart_rx`. The receiver assembles the byte and passes it to TX over the internal 8-bit `echo_data` signal. Echo control raises `send_req` when `data_valid` is high and `busy` is low. TX serializes the byte and returns it on `uart_tx`.

```mermaid
flowchart LR
    pc_tx[PC serial TX] -->|uart_rx| rx[FPGA UART RX]
    rx -->|8-bit echo_data| tx[FPGA UART TX]
    rx -->|data_valid| control[Echo control]
    tx -->|busy| control
    control -->|send_req| tx
    tx -->|uart_tx| pc_rx[PC serial RX]
```

The wrapper handles one byte at a time. Send the next byte after the previous echo finishes. If RX pulses `data_valid` while TX is busy, that byte is dropped.

## Verification performed

### TX in isolation

| Test | What was checked |
| --- | --- |
| Reset and idle | After the active reset clock edge, TX was in `IDLE`, `tx` was high, and `busy` was low. |
| Alternating-bit waveform | An early run used `8'h55` to inspect LSB-first transmission and verify that each bit lasted 100 clock cycles. |
| Input changes during a frame | The test sent `8'hFF`, then changed the input bus to `8'h00`. The checker reconstructed `FF` from the serial line. |
| Request while busy | The test pulsed a request for `A6` during the first frame. The first byte was preserved, and a later request after TX returned to idle transmitted `A6`. |
| Stop bits and idle return | The checker sampled both stop bits high and confirmed that `busy` was low at the end of the passing run at **20040 ns**. |
| Stop-bit checker failure path | A deliberate failing run exercised the checker’s error branch while the testbench was being built. |
| Missing-frame timeout | With the final request withheld, `FF` still passed and the simulation reported a fatal timeout at **28000 ns**. |

### RX in isolation

The RX testbench drives the serial line directly, so the receiver can be exercised independently of TX. The table records the initial RX runs before the synchronizer was added. The current `UART_Rx_tb.sv` runs the **recovery after a false start** case.

| Test | Observed result |
| --- | --- |
| Valid `A6` frame | RX assembled the byte and raised `data_valid` at **9525 ns**. |
| Bad stop bit | The test drove the stop bit low. RX raised `framing_error` at **9525 ns** while `data_valid` stayed low. |
| Short false start | The test drove `rx` low for 200 ns and then held it high. Neither output flag rose by **10025 ns**. |
| Recovery after a false start | A full `A6` frame followed the short pulse without a reset. RX accepted the later byte at **10725 ns**. |

### TX-to-RX loopback

The first integration test sent `A6` through TX and RX. The two-byte test then sent **`A6` followed by `35`** without resetting between frames. The driver waited for `busy` to fall before issuing the second request, and the checker verified both bytes on separate `data_valid` events. A framing error, byte mismatch, or missing response causes `$fatal`.

| Configuration | `A6` received | `35` received | Result |
| --- | ---: | ---: | --- |
| 100 clocks per bit, before input synchronizer | 9535 ns | 19545 ns | Both bytes matched |
| 100 clocks per bit, with input synchronizer | 9555 ns | 19565 ns | Both bytes matched |
| 868 clocks per bit, with input synchronizer | 82515 ns | 169325 ns | Both bytes matched |

The last data bit of `35` is `0`, so this test also puts a visible rising edge on the wire at the start of its stop bit.

### End-to-end serial echo

The testbench acts as a PC at the serial pins. Its driver sends a start bit, eight data bits LSB first, and a stop bit on `uart_rx`. The checker waits for the falling edge of `uart_tx`, waits **13020 ns** to reach the center of data bit 0, then samples every **8680 ns**. It checks the reconstructed byte and the high stop bit separately.

| Test | Observed result |
| --- | --- |
| Single-byte echo | `A6` came back with a high stop bit at **164965 ns**. |
| Two-byte echo on one reset | `A6` passed at **164965 ns** and `35` passed at **334265 ns**. The run finished at **338605 ns**, after the second echoed stop bit. |
| Wrong byte | In a separate test run, sending `36` while expecting `35` triggered the byte-mismatch error. |
| Missing second echo | In a separate test run, withholding the second input frame let `A6` pass and triggered the timeout at **400000 ns**. |

The checked-in echo testbench runs the two-byte case. After checking the first echoed stop bit, it waits another **4340 ns** and sets `first_echo_done` so the driver can start the second frame.

## Debugging notes

| Issue encountered | What fixed it |
| --- | --- |
| The TX checker missed the next start edge after the first frame. | Delayed `busy` prints inside the receive loop kept it from listening for the next edge. Moving those prints to a separate block let the checker re-arm immediately. |
| A data mismatch check used the current input bus. | The TX testbench captures the expected byte on the accepted request edge. That snapshot is still valid when the driver changes `data` during the frame. |
| `rx_data` showed `00` even though RX was sampling bits. | Clearing `rx_data` every clock erased earlier samples. The receiver now collects bits across the frame and clears the register at reset or when it sees a candidate start. Only the status flags are cleared every clock to make them pulses. |
| A testbench could wait forever for a flag or a start edge. | An independent timeout reports missing activity while the event-driven checker waits. The short-pulse test deliberately expects silence, so it passes after its observation window and fails immediately if either flag rises. |
| The first loopback had incorrect connections. | Correcting the positional RX port order and connecting TX’s output to RX’s input gave the serial line one driver. |
| Both bytes matched after the timing refactor, but they arrived 490 ns early. | The RX start-check branch used the wrong counter condition and exited after one clock. Comparing `baud_count` with the actual half-bit threshold restored midpoint sampling. Checking the timestamps exposed a bug that a byte comparison alone missed. |

### Echo wrapper and testbench

| Issue encountered | What fixed it |
| --- | --- |
| The first wrapper put signal connections inside `#(...)` and mixed positional and named ports. | The `#(...)` list now overrides `CLKS_PER_BIT`. Each instance connects its signals by name, with RX driving the shared byte and the wrapper generating `send_req` from `data_valid` and `busy`. |
| Icarus Verilog reported a missing root module or source file. | The `-s` argument uses the module name inside the file. The wrapper module is `UART_Echo` in `UART_Echo_Top.sv`, and the testbench module is `UART_Echo_test` in `UART_Echo_Top_tb.sv`. |
| The input start bit was one clock cycle short, and the first timeout expired before the echo could start. | The input driver now holds each bit for **8680 ns**. The two-byte test allows **400000 ns** for both echoes to complete. |
| Sending the two input frames back to back could drop the second byte. | TX could still be busy when RX pulsed `data_valid` for the second byte. The checker now signals `first_echo_done` after the first echoed stop bit finishes, and the driver waits for it. |
| A correctly echoed `A6` could be compared against `35`. | The driver could update `data` before the checker compared the first echo. The checker now selects the expected byte by frame index and reports byte mismatches and stop-bit errors separately. |

## Run the simulations

Use Icarus Verilog with SystemVerilog enabled. The commands below run from the repository root in PowerShell. Each testbench includes the RTL files it uses.

```powershell
# Transmitter
iverilog -g2012 -s UART_Tx_tb -o UART_Tx_tb.vvp UART_Tx_tb.sv
if ($LASTEXITCODE -eq 0) { vvp .\UART_Tx_tb.vvp }

# Receiver
iverilog -g2012 -s UART_Rx_tb -o UART_Rx_tb.vvp UART_Rx_tb.sv
if ($LASTEXITCODE -eq 0) { vvp .\UART_Rx_tb.vvp }

# TX-to-RX loopback
iverilog -g2012 -s UART_Tx_Rx -o UART_Tx_Rx_tb.vvp UART_Tx_Rx_tb.sv
if ($LASTEXITCODE -eq 0) { vvp .\UART_Tx_Rx_tb.vvp }

# End-to-end serial echo
iverilog -g2012 -s UART_Echo_test -o UART_Echo_test.vvp UART_Echo_Top_tb.sv
if ($LASTEXITCODE -eq 0) { vvp .\UART_Echo_test.vvp }
```

The loopback testbench uses `BIT_CLKS = 868`. Set it to `100` and recompile to reproduce the default-timing result. To inspect the latest loopback waveform in GTKWave, run `gtkwave .\UART_Tx_Rx.vcd` and add `send_req`, `busy`, `tx`, `Rx1.rx_sync`, `rx_data`, `data_valid`, and `framing_error`.

For the echo waveform, run `gtkwave .\UART_Echo_Top.vcd` and add `uart_rx`, `uart_tx`, and `first_echo_done`. Expand `DUT` to see how `data_valid`, `busy`, and `send_req` relate to the outgoing frame.

## Repository files

| File | Purpose |
| --- | --- |
| [UART_Tx.sv](UART_Tx.sv) | Byte capture, bit timing, and serial transmission |
| [UART_Rx.sv](UART_Rx.sv) | Input synchronization, midpoint sampling, and frame status |
| [UART_Tx_tb.sv](UART_Tx_tb.sv) | Directed TX stimulus and self-checking serial comparisons |
| [UART_Rx_tb.sv](UART_Rx_tb.sv) | Directed RX stimulus and false-start recovery check |
| [UART_Tx_Rx_tb.sv](UART_Tx_Rx_tb.sv) | Two-byte TX-to-RX loopback testbench |
| [UART_Echo_Top.sv](UART_Echo_Top.sv) | `UART_Echo` wrapper connecting the receiver and transmitter |
| [UART_Echo_Top_tb.sv](UART_Echo_Top_tb.sv) | Self-checking serial echo testbench |
| `UART_Tx.vcd`, `UART_Rx.vcd`, `UART_Tx_Rx.vcd`, `UART_Echo_Top.vcd` | Recorded simulation waveforms |
| `*.vvp`, `*.svvp` | Generated Icarus Verilog simulation files |

## Next milestone · Spartan-7 serial echo

- [x] Build the echo wrapper and verify that `A6` and `35` return in order in simulation.
- [ ] Confirm the board clock frequency and UART pins, then choose `CLKS_PER_BIT` for the selected terminal baud and add the Vivado constraints.
- [ ] Run synthesis and implementation, review timing, and generate a bitstream.
- [ ] Program the SP7-MINI and verify that a byte sent from a PC serial terminal comes back with local echo disabled.
