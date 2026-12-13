# Whole group design: interfaces (13 Dec 2026)

GCSG project, group 2. Top: M. Sellami. Branch
`team-project-integrated`. This file lists what the top level connects.
The faults that were closed on the way are in `integration_log.md`.

## 1. Blocks

| Block | Owner | State |
|---|---|---|
| Reset synchronizer | M. Sellami (Top) | in the top level |
| DataPath | A. Karki | as delivered, in the top level |
| Period hold | M. Sellami | new, in the top level |
| UART | P. Princejot | as delivered, in the top level |
| Registers | S. Puthur Jose | as delivered, in the top level |
| Sine generator | M. Sellami (block of `main`) | in the top level |
| VGA timing | M. Sellami (block of `main`) | in the top level |
| VGA image | M. Sellami (block of `main`) | in the top level |

The files of the teammates are in `blocks/` exactly as they were sent.

## 2. What is connected

```
 rst_i ----> [rst_sync] --rst_sync_s--> rst_i of all other blocks

 sensor_i -> [DataPath] -- period_o, latch_o --> [per_hold]
             [per_hold] -- period_o, status_o -> ro_regs_i of Registers

 rx_i -----> [  UART  ] -- ascii_o, rx_ready_o --> rx_data_i, rx_valid_i
 tx_o <----- [        ] <- ascii_i, start_tx_i --- tx_data_o, tx_start_o
                        -- tx_ready_o -----------> tx_busy_i
 test_o <--- [        ] <- reg_bit_i -------------- CTRL bit 1

 err_o <---- [Registers] -- rw_regs_o, CTRL bits 2 and 3 --> sine_gen,
                                                             vga_image

 sine_value_o <-------- [sine_gen]
 hsync_n_o, vsync_n_o <- [vga_sync] -- black, line, pixel --> [vga_image]
 red_o, green_o, blue_o <------------------------------------ [vga_image]
```

The signals on the right of the UART are the ports of the Registers.

Read-only registers of the Registers block (`ro_regs_i`):

| Address | Name | Source |
|---|---|---|
| 0x8 | STATUS | `status_o` of per_hold, bit 1 = a period is stored |
| 0x9 | PERIOD_0 | stored period, bits 7 to 0 |
| 0xA | PERIOD_1 | stored period, bits 15 to 8 |
| 0xB | PERIOD_2 | stored period, bits 23 to 16 |
| 0xC | PERIOD_3 | stored period, bits 31 to 24 |
| 0xD | SINE_SAMPLE | constant 0 |
| 0xE, 0xF | reserved | constant 0 |

The top level has only component instances. It has no logic and no
signal assignment.

## 3. Pins

`constr/gcsg.xdc`, ZYBO. The pins are the ones of the design on `main`
with the port names of this top level; `err_o` is new, on Pmod JC next
to `test_o`.

## 4. Testbenches

`make` runs every testbench in `tb/`, `make tb_gcsg_top` the one of the
whole system. It checks the wiring of the top level at the pins: the PC
sends commands at `rx_i` and reads the replies at `tx_o`, the pendulum
is played at `sensor_i`.

| Test | Path |
|---|---|
| T1, T2 | reset and start of all blocks |
| T3 | write and read back: UART, Registers, UART |
| T4 | baud rate and frequency from CTRL: UART, sine_gen |
| T5 | period: DataPath, per_hold, Registers, UART |
| T6 | rejected write: `err_o` |
| T7 | amplitude from CTRL: sine_gen |
| T8 | picture of four frames: vga_sync, vga_image |
| T9 | reset in a run |
