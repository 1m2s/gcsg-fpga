========================================================================
GCSG Project (Group 2) - UART Block Documentation
Author       : Princejot Princejot (MatrNr: 27845273)
Top Entity   : uart_top_br_e (Architecture: uart_top_br_a)
Package      : work.uart_p (uart_p.vhd)
Standard     : VHDL-93 compatible | Single 125 MHz Clock Domain (Zybo)
Reset        : Asynchronous Active-High (rst_i = '1' resets block)
========================================================================

1. FILES & COMPILE ORDER
   1) uart_p.vhd              - Package with clock, width, and baud constants
   2) uart_baudrate_dual.vhd  - Dual 9600/19200 baud pulsed-enable generator
   3) uart_rx.vhd             - 8N1 UART Receiver (PC -> Registers)
   4) uart_tx.vhd             - 8N1 UART Transmitter (DataPath -> PC)
   5) uart_top_br.vhd         - Top-level UART block (instantiate in Top)
   6) tb_uart_top_br.vhd      - Self-checking testbench (use "run all")

2. PACKAGE CONSTANTS (work.uart_p)
   - clk_freq_c   : positive := 125_000_000   (125 MHz -> 8 ns period)
   - uart_width_c : positive := 8
   - br_9600_c    : positive := 13021         (br_9600_2_c  := 6510)
   - br_19200_c   : positive := 6510          (br_19200_2_c := 3255)
   - br_max_cnt_c : positive := 13021

3. PORT INTERFACE (uart_top_br_e)
   Generics: None (all constants are provided via work.uart_p)

   Port Name    Dir  Type                                      Description
   -----------  ---  ----------------------------------------  ----------------------------------------
   clk_i        in   std_logic                                 125 MHz system clock
   rst_i        in   std_logic                                 Asynchronous active-high reset
   rx_i         in   std_logic                                 External serial RX pin (8N1, idle high)
   tx_o         out  std_logic                                 External serial TX pin (8N1, idle high)
   start_tx_i   in   std_logic                                 1-cycle TX start pulse (from DataPath)
   reg_bit_i    in   std_logic                                 Baud select from Registers (reg09_o(0)):
                                                               '0' = 9600 baud, '1' = 19200 baud
   rx_ready_o   out  std_logic                                 1-cycle valid pulse (to Registers: rx_ready_i)
   tx_ready_o   out  std_logic                                 1-cycle done pulse (to DataPath)
   test_o       out  std_logic                                 Optional debug monitor (may be left open)
   ascii_i      in   std_logic_vector(uart_width_c-1 downto 0) Byte to transmit (from DataPath)
   ascii_o      out  std_logic_vector(uart_width_c-1 downto 0) Stable received byte (to Registers: ascii_rx_i)

4. OUTPUT TIMING & DESIGN NOTES
   - RX Handshake (rx_ready_o / ascii_o):
     * rx_ready_o pulses high for strictly 1 clock cycle (8 ns) at the
       midpoint of a valid ('1') stop bit, allowing seamless back-to-back
       reception from the PC with zero idle gap.
     * ascii_o is double-buffered and latched 1 clock cycle before
       rx_ready_o pulses, ensuring stable data for the Registers block.
     * Short idle glitches on rx_i are rejected at the start-bit midpoint.
     * Framing errors (stop bit = '0') suppress rx_ready_o and leave
       ascii_o unchanged while recovering cleanly on the next valid byte.

   - TX Handshake (start_tx_i / ascii_i / tx_ready_o):
     * start_tx_i must be pulsed high for 1 clock cycle (8 ns) with
       ascii_i valid on the same rising clock edge.
     * ascii_i is latched immediately when TX is idle; extra start_tx_i
       pulses while TX is busy are ignored without corrupting the frame.
     * tx_ready_o pulses high for strictly 1 clock cycle (8 ns) right
       after the full stop bit completes, signaling DataPath to send the
       next byte.

   - Architecture:
     * Full-duplex safe: RX and TX each instantiate an independent
       uart_baudrate_dual_e block so RX start-bit resynchronization never
       disrupts an ongoing TX transfer.
     * Pure single-clock synchronous design (125 MHz) using pulsed-enable
       logic, 2-FF RX input synchronization, and synchronous edge detection.

5. TESTBENCH COVERAGE (tb_uart_top_br.vhd)
   Run in Vivado or GHDL using "run all" (~17 ms simulated time):
   - Test 1: 9600 baud multi-byte BCD TX loopback (15, 67, 84, 10, 03)
   - Test 2: 9600 baud seamless back-to-back PC RX (F1, 98, F8, FF)
   - Test 3: Runtime switch to 19200 baud + loopback (55, AA, 00, FF)
   - Test 4: 19200 baud simultaneous full-duplex TX (A5) + RX (F2)
   - Test 5: 200 ns idle RX glitch rejection + recovery
   - Test 6: Framing error (stop bit = '0') rejection + recovery
   - Continuous monitors verify 1-clock-cycle (8 ns) pulse widths on both
     rx_ready_o and tx_ready_o and report total error count at completion.
