# Vivado results (5 Dec 2026)

Vivado 2024.2, xc7z010clg400-1, 125 MHz, `constr/gcsg.xdc` with the
clock, 32 pins and the timing exceptions. Run on a Windows laptop.

## Simulation: 14 of 14 pass, 0 failed

| Testbench | Checks |
|---|---|
| tb_gcsg_top | 217 |
| tb_baud_gen | 59 |
| tb_cmd_dec | 234 |
| tb_per_meas | 190 |
| tb_reg_file | 114 |
| tb_rst_sync | 16 |
| tb_sens_in | 172 |
| tb_sine_gen | 61 |
| tb_tx_seq | 152 |
| tb_uart_rx | 124 |
| tb_uart_top | 121 |
| tb_uart_tx | 321 |
| tb_vga_image | 132 |
| tb_vga_sync | 126 |

2039 checks in total.

## Synthesis

0 errors, 0 critical warnings, 13 warnings, 0 latches.
330 LUTs, 234 flip-flops, 0 BRAM, 0 DSP, 32 pins.

The 13 warnings: port bits without a load (`pixel_count_i` bits 9 and
8 in vga_image, `write_data_i` bits 7 to 4 in reg_file, each printed
twice) and one note that the design is too small for parallel
synthesis.

## Implementation

0 errors, 0 critical warnings, 0 warnings. 532 of 532 nets routed.

| Resource | Used | Of | Percent |
|---|---|---|---|
| LUTs | 340 | 17600 | 1.93 |
| Flip-flops | 240 | 35200 | 0.68 |
| Latches | 0 | | |
| Slices | 121 | 4400 | 2.75 |
| Block RAM | 0 | 60 | 0 |
| DSP | 0 | 80 | 0 |
| Pins | 32 | 100 | 32 |
| Clock buffers | 1 | 32 | 3.13 |

| Block | LUTs | Flip-flops |
|---|---|---|
| rst_sync | 0 | 2 |
| sens_in | 14 | 22 |
| per_meas | 54 | 71 |
| uart_top (baud_gen, uart_rx, uart_tx) | 49 | 52 |
| cmd_dec | 30 | 25 |
| reg_file | 0 | 4 |
| tx_seq | 62 | 12 |
| sine_gen | 31 | 18 |
| VGA (vga_sync and vga_image) | 102 | 34 |

Vivado counts the logic of vga_image in vga_sync, so the two blocks
share one row.

Design rule check: 1 warning (ZPS7-1, the processor part of the Zynq
is not used). Methodology check: 0 findings. Every pin has LVCMOS33
and a fixed place; `rx_line_i` has its pull-up.

## Timing

All constraints met, 614 endpoints.

| Check | Slack |
|---|---|
| Setup (WNS) | 0.376 ns |
| Hold (WHS) | 0.048 ns |
| Reset release, setup side | 2.515 ns |
| Reset release, hold side | 0.852 ns |

Longest path: `vga_sync/pixel_count_s[2]` to `vga_image/green_s[5]`,
7.499 ns, 9 logic levels.

The three asynchronous inputs each end in a two flip-flop
synchronizer; the 6 flip-flops carry ASYNC_REG.

## Power and bitstream

0.101 W in total, 0.008 W of it dynamic. The bitstream was written.