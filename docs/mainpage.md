# GCSG: Gravity Calculator and Sine Generator

VHDL design for the Digilent Zybo (125 MHz clock). A light gate times a
pendulum and sends the period to the PC over UART. The PC sets the sine
generator through registers. The sine is shown on a VGA screen.

RWU Weingarten, Digital Circuit Design, Prof. Siggelkow.
Author: M.Sellami.

## Block diagram

Click a block to open its page.

\dot
digraph gcsg {
  rankdir=LR;
  newrank=true;
  node [fontname="Helvetica", fontsize=11];
  edge [fontname="Helvetica", fontsize=9];

  // pins of the board
  node [shape=plaintext];
  { rank=same; rst_i; sens_i; rx_line_i; }
  { rank=same; tx_line_o; baud_tick_o; sine_value_o; sync_o; rgb_o; }
  sync_o [label="hsync_n_o\nvsync_n_o"];
  rgb_o  [label="red_o\ngreen_o\nblue_o"];

  subgraph cluster_top {
    label="gcsg_top_e";
    URL="\ref gcsg_top_e";
    style=rounded;
    node [shape=box, style="rounded,filled", fillcolor="#e8eef8"];

    rst_sync  [URL="\ref rst_sync_e"];
    sens_in   [URL="\ref sens_in_e"];
    per_meas  [URL="\ref per_meas_e"];
    tx_seq    [URL="\ref tx_seq_e"];
    cmd_dec   [URL="\ref cmd_dec_e"];
    reg_file  [URL="\ref reg_file_e"];
    sine_gen  [URL="\ref sine_gen_e"];
    vga_sync  [URL="\ref vga_sync_e"];
    vga_image [URL="\ref vga_image_e"];

    subgraph cluster_uart {
      label="uart_top_e";
      URL="\ref uart_top_e";
      style="rounded,dashed";
      baud_gen [URL="\ref baud_gen_e"];
      uart_rx  [URL="\ref uart_rx_e"];
      uart_tx  [URL="\ref uart_tx_e"];
    }
  }

  // reset
  rst_i -> rst_sync;
  rst_sync -> sens_in [label="rst_sync_s\n(all blocks)", style=dashed];

  // pendulum
  sens_i -> sens_in;
  sens_in -> per_meas [label="pass"];
  per_meas -> tx_seq [label="period\nvalid, timeout"];

  // UART
  rx_line_i -> uart_rx;
  baud_gen -> uart_rx [label="baud tick"];
  baud_gen -> uart_tx [label="baud tick"];
  baud_gen -> baud_tick_o;
  uart_tx -> tx_line_o;
  uart_rx -> cmd_dec [label="byte, valid"];
  tx_seq -> uart_tx [label="byte, start"];
  uart_tx -> tx_seq [label="done", constraint=false];

  // commands and registers
  cmd_dec -> reg_file [label="address, write"];
  reg_file -> cmd_dec [label="read value", constraint=false];
  cmd_dec -> tx_seq [label="reply"];
  tx_seq -> cmd_dec [label="ack", constraint=false];
  reg_file -> baud_gen [label="baud bit", constraint=false];
  reg_file -> sine_gen [label="frequency\namplitude"];
  reg_file -> vga_image [label="frequency\namplitude"];

  // sine and VGA
  sine_gen -> sine_value_o;
  vga_sync -> sync_o;
  vga_sync -> vga_image [label="line, pixel\nblack"];
  vga_image -> rgb_o;
}
\enddot

## Messages

The examples come from the top level testbench (tb_gcsg_top.vhd).

\dot
digraph messages {
  rankdir=TB;
  nodesep=3;
  ranksep=0.25;
  node [shape=point, width=0, height=0];
  edge [fontname="Helvetica", fontsize=10];

  // one column per side, one row per message, time runs down
  pc0 [shape=box, label="PC", fontname="Helvetica", width=0.8];
  fpga0 [shape=box, label="FPGA", fontname="Helvetica", width=0.8];
  { rank=same; pc0; fpga0; }
  { rank=same; pc1; fpga1; }
  { rank=same; pc2; fpga2; }
  { rank=same; pc3; fpga3; }
  { rank=same; pc4; fpga4; }
  { rank=same; pc5; fpga5; }
  { rank=same; pc6; fpga6; }
  { rank=same; pc7; fpga7; }
  { rank=same; pc8; fpga8; }
  { rank=same; pc9; fpga9; }
  { rank=same; pc10; fpga10; }

  // lifelines
  edge [dir=none, color=gray];
  pc0 -> pc1 -> pc2 -> pc3 -> pc4 -> pc5 -> pc6 -> pc7 -> pc8 -> pc9
    -> pc10;
  fpga0 -> fpga1 -> fpga2 -> fpga3 -> fpga4 -> fpga5 -> fpga6 -> fpga7
    -> fpga8 -> fpga9 -> fpga10;

  // messages: PC to FPGA points right, FPGA to PC points left
  edge [color=black];
  pc1 -> fpga1 [dir=forward, label="W0106 CR"];
  pc2 -> fpga2 [dir=back, label="W0106 CR LF"];
  pc3 -> fpga3 [dir=forward, label="R00 CR"];
  pc4 -> fpga4 [dir=back, label="R0047 CR LF"];
  pc5 -> fpga5 [dir=forward, label="W0000 CR"];
  pc6 -> fpga6 [dir=back, label="E6 CR LF"];
  pc7 -> fpga7 [style=dashed, label="the FPGA sends these by itself"];
  pc8 -> fpga8 [dir=back, label="P0000073 CR LF"];
  pc9 -> fpga9 [dir=back, label="T CR LF"];
}
\enddot

| Message | Sent by | Meaning |
|---|---|---|
| W0106 CR | PC | Write the value 06 to register 01 (CTRL) |
| W0106 CR LF | FPGA | Write done, register 01 now holds 06 |
| R00 CR | PC | Read register 00 (ID) |
| R0047 CR LF | FPGA | Register 00 holds 47 |
| W0000 CR | PC | Write 00 to register 00 |
| E6 CR LF | FPGA | Rejected: register 00 is read only |
| P0000073 CR LF | FPGA | New pendulum period, 7 BCD digits in microseconds |
| T CR LF | FPGA | Timeout: no new period within the time limit |

All numbers are hexadecimal, except the BCD digits of P. The PC ends a
command with CR, and the FPGA ignores LF. Every message of the FPGA ends
with CR LF. The other error codes are E1 (letter not W or R), E2 (wrong
length or not a digit), E3 (too long), E4 (no such register) and E5
(value out of range).

## Blocks

| Block | Job |
|---|---|
| \ref rst_sync_e | Reset from the button: set at once, released at a rising edge |
| \ref sens_in_e | Light gate: synchronized, debounced, one pulse per passage |
| \ref per_meas_e | Pendulum period in microseconds (BCD), or a timeout |
| \ref uart_top_e | Baud generator, receiver and transmitter |
| \ref cmd_dec_e | Reads the commands from the PC, writes or reads a register |
| \ref reg_file_e | Registers ID and CTRL |
| \ref tx_seq_e | Sends the reply, the timeout T and the period P to the PC |
| \ref sine_gen_e | Sine values, 1 kHz or 2 kHz, full or half amplitude |
| \ref vga_sync_e | VGA timing: sync pulses and line and pixel counts |
| \ref vga_image_e | Draws the sine curve on the screen |