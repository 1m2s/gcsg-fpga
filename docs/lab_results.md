# Lab results (7 Dec 2026)

The design on the real board: Digilent Zybo, pendulum with light gate,
USB-UART adapter, VGA monitor and oscilloscope. Lab PC with Ubuntu and
Vivado 2024.2. Run on 7 Dec 2026 between 12:02 and 12:13 (the clock in
the pictures).

Every number on this page is read from one of the 16 pictures in
`docs/img/lab/`. What the pictures do not show is listed at the end.

## Setup

| Part | Connection |
|---|---|
| Board | Zybo, xc7z010, programmed through JTAG from the Hardware Manager |
| Light gate | `sens_i`, Pmod JD |
| USB-UART adapter | `rx_line_i` and `tx_line_o`, Pmod JE, `/dev/ttyUSB0` on the PC |
| Oscilloscope CH1 | one bit of `sine_value_o`, Pmod JB: bit 7 at full amplitude, bit 6 at half amplitude |
| Oscilloscope CH2 | `baud_tick_o`, Pmod JC |
| Monitor | VGA connector of the board |

Two terminals on the lab PC:

- Left: the PC program, `./build/gcsg_pc 2.763 /dev/ttyUSB0`. It only
  reads. It prints the periods, g and the replies of the FPGA.
- Right: the commands, each sent with `printf '<command>\r' >
  /dev/ttyUSB0`.

![Vivado on the lab PC](img/lab/15_vivado_programmed.jpg)

Picture 15: the Tcl Console of Vivado on the lab PC. hw_server
v2024.2, the last line is `Programmed: xc7z010_1`.

## Gravity

Pendulum length $L = 2.763\ \text{m}$. The FPGA sends the period $T$ in
microseconds, the PC program calculates

$$g = \frac{4\pi^2 L}{T^2}$$

| Value | In the pictures |
|---|---|
| $T$ | 3.332306 s to 3.333652 s |
| $g$ | 9.815 m/s² to 9.823 m/s² |
| Periods of the first run (9600 baud) | 136, with 1 timeout |
| Periods of the second run (19200 baud) | 48, with 0 timeouts |
| Ignored lines | 0 in both runs |

Check by hand with $T = 3.3327\ \text{s}$:
$g = \dfrac{4\pi^2 \cdot 2.763}{3.3327^2} = 9.821\ \text{m/s}^2$.
This is about 0.1 % above 9.81 m/s².

The first line after a start has only $T$: the program needs two
periods before it prints g (pictures 11 and 13).

## ID register

`R00` reads the ID register. The reply is `0x47`, the character G.

![R00 twice](img/lab/01_terminal_read_id_r00.jpg)

Picture 01, 12:02: `R00` sent twice, two times
`Reply R: register 0x00 holds 0x47`. The periods go on between the
replies.

## Sine generator: CTRL bits 2 and 3

CTRL is the register at address `0x01`. Bit 2 is the frequency
('0' = 1 kHz, '1' = 2 kHz), bit 3 is the amplitude ('0' = full,
'1' = half).

| Command | Reply | CTRL | Frequency | Amplitude | Monitor | Oscilloscope |
|---|---|---|---|---|---|---|
| (reset) | | `0x00` | 1 kHz | full | picture 02 | picture 03 |
| `W0104` | `W: register 0x01 holds 0x04` | `0x04` | 2 kHz | full | picture 04 | picture 06 |
| `W0108` | (not in a picture) | `0x08` | 1 kHz | half | picture 07 | picture 08 |
| `W010C` | `W: register 0x01 holds 0x0C` | `0x0C` | 2 kHz | half | picture 16 | picture 10 |

![W0104](img/lab/05_terminal_write_w0104.jpg)

Picture 05, 12:03: `W0104`, reply `Reply W: register 0x01 holds 0x04`.

![W0108 and W010C](img/lab/09_terminal_write_w0108_w010c.jpg)

Picture 09, 12:06: `W0108` and `W010C` sent, the last reply on the
screen is `Reply W: register 0x01 holds 0x0C`.

### Monitor

The picture is 640 pixels wide. One period is 256 pixels at 1 kHz and
128 pixels at 2 kHz, so the monitor shows 2.5 or 5 periods. The grey
line is the axis.

| | Full amplitude | Half amplitude |
|---|---|---|
| 1 kHz | ![1 kHz, full](img/lab/02_vga_1khz_full.jpg) | ![1 kHz, half](img/lab/07_vga_1khz_half.jpg) |
| 2 kHz | ![2 kHz, full](img/lab/04_vga_2khz_full.jpg) | ![2 kHz, half](img/lab/16_vga_2khz_half.jpg) |

Pictures 02, 07, 04 and 16.

### Oscilloscope

CH1 (yellow) is the highest bit of the sine value that still changes.
The sine value is unsigned: 0 to 255 with the middle 128 at full
amplitude, 0 to 127 with the middle 64 at half amplitude. So bit 7 is
a square wave with the sine frequency at full amplitude. At half
amplitude bit 7 stays '0' and bit 6 is that square wave.

| Picture | CTRL | Bit on CH1 | Frequency on the screen | Low and high level (cursors) |
|---|---|---|---|---|
| 03 | `0x00` | 7 | 1.00 kHz | 40 mV, 3.40 V |
| 06 | `0x04` | 7 | 2.00 kHz | -40 mV, 3.32 V |
| 08 | `0x08` | 6 | 1.00 kHz | 40 mV, 3.32 V |
| 10 | `0x0C` | 6 | 2.00 kHz | -120 mV, 3.32 V |

Time base 500 µs per division, CH1 2 V per division.

| | Full amplitude, bit 7 | Half amplitude, bit 6 |
|---|---|---|
| 1 kHz | ![bit 7, 1 kHz](img/lab/03_scope_bit7_1khz_full.jpg) | ![bit 6, 1 kHz](img/lab/08_scope_bit6_1khz_half.jpg) |
| 2 kHz | ![bit 7, 2 kHz](img/lab/06_scope_bit7_2khz_full.jpg) | ![bit 6, 2 kHz](img/lab/10_scope_bit6_2khz_half.jpg) |

Pictures 03, 08, 06 and 10. CH2 (blue) is `baud_tick_o`. One baud tick
is 8 ns long and comes every 6.51 µs at 9600 baud; at 500 µs per
division and 1 MSa/s the single pulses cannot be seen, the trace is a
line.

## Baud rate: CTRL bit 1

Bit 1 of CTRL is the baud rate ('0' = 9600, '1' = 19200). The PC
program cannot switch the FPGA: the FPGA is switched with `W0102`,
then the program is stopped and started again with `19200`.

![Change to 19200 baud](img/lab/11_terminal_19200_baud.jpg)

Picture 11, 12:08:

- `W0100`: reply `Reply W: register 0x01 holds 0x00`, still at 9600
  baud.
- `W0102`: the FPGA changes to 19200 baud.
- Ctrl+C: `Periods: 136, timeouts: 1, replies: 6, ignored lines: 0`.
- `./build/gcsg_pc 2.763 /dev/ttyUSB0 19200`: the first line says
  `serial port at 19200 baud`, then the periods and g come as before.

![Back to 9600 baud](img/lab/13_terminal_back_to_9600_baud.jpg)

Picture 13, 12:11: `W0100` sets the FPGA back to 9600 baud. Ctrl+C:
`Periods: 48, timeouts: 0, replies: 4, ignored lines: 0`. The program
is started again with `9600` (`serial port at 9600 baud`) and
the periods and g come as before.

## Rejected commands

Sent at 19200 baud. The error codes are the constants
`error_code_..._c` of `src/gcsg_pkg.vhd`.

| Command | Reply | Meaning | Picture |
|---|---|---|---|
| `W01000` | `E: error code 3` | too long: 6 characters, a write has 5 | 12 |
| `W0150` | `E: error code 5` | out of range: bit 6 and bit 4 are not stored in CTRL | 12 |
| `W01FFF` | `E: error code 3` | too long | 13 |

![E3 and E5](img/lab/12_terminal_errors_e3_e5.jpg)

Picture 12, 12:09: `W01000` gives error code 3, `W0150` gives error
code 5. The periods go on after each rejected command.

`W0000` (a write to the ID register) was sent too (picture 13). Its
reply is above the part of the terminal that the picture shows.

## Lower case commands

The command letter may be `w` or `r`, and the hexadecimal digits may
be lower case.

![Lower case](img/lab/14_terminal_lower_case_commands.jpg)

Picture 14, 12:13:

| Command | Reply |
|---|---|
| `w0100` | `Reply W: register 0x01 holds 0x00` |
| `w010c` | `Reply W: register 0x01 holds 0x0C` |
| `r00` | `Reply R: register 0x00 holds 0x47` |

## The 16 pictures

| File in `docs/img/lab/` | Shows |
|---|---|
| `01_terminal_read_id_r00.jpg` | `R00`, ID register `0x47`, periods and g |
| `02_vga_1khz_full.jpg` | Monitor, CTRL `0x00`: 1 kHz, full amplitude |
| `03_scope_bit7_1khz_full.jpg` | Oscilloscope, bit 7 of the sine value, 1.00 kHz |
| `04_vga_2khz_full.jpg` | Monitor, CTRL `0x04`: 2 kHz, full amplitude |
| `05_terminal_write_w0104.jpg` | `W0104` and its reply |
| `06_scope_bit7_2khz_full.jpg` | Oscilloscope, bit 7 of the sine value, 2.00 kHz |
| `07_vga_1khz_half.jpg` | Monitor, CTRL `0x08`: 1 kHz, half amplitude |
| `08_scope_bit6_1khz_half.jpg` | Oscilloscope, bit 6 of the sine value, 1.00 kHz |
| `09_terminal_write_w0108_w010c.jpg` | `W0108`, `W010C` and the reply `0x0C` |
| `10_scope_bit6_2khz_half.jpg` | Oscilloscope, bit 6 of the sine value, 2.00 kHz |
| `11_terminal_19200_baud.jpg` | `W0102`, counts of the first run, start at 19200 baud |
| `12_terminal_errors_e3_e5.jpg` | `W01000` gives E3, `W0150` gives E5, at 19200 baud |
| `13_terminal_back_to_9600_baud.jpg` | `W01FFF` gives E3, counts of the second run, start at 9600 baud |
| `14_terminal_lower_case_commands.jpg` | `w0100`, `w010c`, `r00` and their replies |
| `15_vivado_programmed.jpg` | Vivado 2024.2 on the lab PC, `Programmed: xc7z010_1` |
| `16_vga_2khz_half.jpg` | Monitor, CTRL `0x0C`: 2 kHz, half amplitude |

## Not in the pictures

- The reply to `W0108` and the reply to `W0000`.
- The reply to `W0102`. It comes at 19200 baud while the PC program
  still reads at 9600 baud.
- The line `Timeout, the periods are deleted` of the 1 timeout of the
  first run. Only the count is in picture 11.
- A single baud tick on the oscilloscope (time base too slow).
- HSYNC and VSYNC on the oscilloscope. The monitor shows a picture
  that stands still.
- The signal of the light gate on the oscilloscope (level and
  polarity).
- The table of `gcsg_all` (simulation, synthesis, timing) on the lab
  PC. It is not in a picture; its summary files are in
  `docs/lab_export/` and its numbers in `docs/vivado_results.md`.
- The STREAM bit (CTRL bit 0). It is stored and used by nothing.
