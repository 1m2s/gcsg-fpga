# Vivado results (7 Dec 2026)

Vivado 2024.2, xc7z010clg400-1, 125 MHz, `constr/gcsg.xdc` with the
clock, 32 pins and the timing exceptions. Run on the Linux PC of the
lab (Ubuntu 24.04.5 LTS) on 7 Dec 2026, with `gcsg_all` of
`scripts/run_gcsg.tcl`: setup, sim, synth, impl, bit and export all
PASS. The summary files of this run are in `docs/lab_export/`.

The first run was on a Windows laptop on 5 Dec 2026 at 21:38, with the
same files. It gave the same numbers. The four pictures on this page
are from that run.

## Simulation: 14 of 14 pass, 0 failed

| Testbench | Checks |
|---|---|
| tb_gcsg_top | 217 |
| tb_baud_gen | 59 |
| tb_cmd_dec | 279 |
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

2084 checks in total.

![Wave of tb_gcsg_top](img/wave_gcsg_top.png)

The whole run of tb_gcsg_top, 0 to 45.4 ms: the FPGA sends P and T by
itself, then come the four commands on `pc_line_s` and their replies
on `fpga_line_s`.

## Synthesis

0 errors, 0 critical warnings, 13 warnings, 0 latches.
334 LUTs, 238 flip-flops, 0 BRAM, 0 DSP, 32 pins.

The 13 warnings: port bits without a load (`pixel_count_i` bits 9 and
8 in vga_image, `write_data_i` bits 7 to 4 in reg_file, each printed
twice) and one note that the design is too small for parallel
synthesis.

![Schematic of gcsg_top_e](img/gcsg_top_schematic.svg)

The elaborated design: each block of gcsg_top_e is one box.

## Implementation

0 errors, 0 critical warnings, 0 warnings. 548 of 548 nets routed.

| Resource | Used | Of | Percent |
|---|---|---|---|
| LUTs | 346 | 17600 | 1.97 |
| Flip-flops | 244 | 35200 | 0.69 |
| Latches | 0 | | |
| Slices | 120 | 4400 | 2.73 |
| Block RAM | 0 | 60 | 0 |
| DSP | 0 | 80 | 0 |
| Pins | 32 | 100 | 32 |
| Clock buffers | 1 | 32 | 3.13 |

| Block | LUTs | Flip-flops |
|---|---|---|
| rst_sync | 0 | 2 |
| sens_in | 14 | 22 |
| per_meas | 52 | 71 |
| uart_top (baud_gen, uart_rx, uart_tx) | 51 | 52 |
| cmd_dec | 35 | 29 |
| reg_file | 0 | 4 |
| tx_seq | 63 | 12 |
| sine_gen | 31 | 18 |
| VGA (vga_sync and vga_image) | 101 | 34 |

Vivado counts the logic of vga_image in vga_sync, so the two blocks
share one row. The blocks add up to 347 LUTs, one more than the
total: Vivado puts two small functions in one LUT across blocks.

Design rule check: 1 warning (ZPS7-1, the processor part of the Zynq
is not used). Methodology check: 0 findings. Every pin has LVCMOS33
and a fixed place; `rx_line_i` has its pull-up.

![Device view](img/device_view.png)

The implemented design in the Device view: most of the logic sits in
clock region X1Y1, next to the pins.

## Timing

All constraints met, 626 endpoints.

| Check | Slack |
|---|---|
| Setup (WNS) | 0.469 ns |
| Hold (WHS) | 0.122 ns |
| Reset release, setup side | 2.262 ns |
| Reset release, hold side | 0.792 ns |

Longest path: `vga_sync/pixel_count_s[1]` to a copy of
`vga_image/green_s[5]`, 7.408 ns, 9 logic levels.

The three asynchronous inputs each end in a two flip-flop
synchronizer; the 6 flip-flops carry ASYNC_REG. The clock domain
crossing check finds these 3 crossings: 3 safe, 0 unsafe.

![Timing summary](img/timing_summary.png)

The Design Timing Summary of the implemented design.

## Power and bitstream

0.101 W in total, 0.008 W of it dynamic. The bitstream was written.
