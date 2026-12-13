# Requirements traceability

Which test proves which requirement. State of 7 Dec 2026, after the
run on the board in the lab. The simulation tests are those of 5 Dec
(commit 2924c7d), the lab pictures are in `docs/lab_results.md`.

- Requirements: the 81 IDs of "Functional Requirements" of
  19 Oct 2026, the same list as chapter 1 of the specification.
- Tests: the 104 tests (T numbers) in the 14 testbenches of `tb/`,
  2084 checks in total.
- A test name such as `tb_per_meas T2` is the comment `-- T2:` in
  `tb/tb_per_meas.vhd`.

## Status words

| Status | Meaning |
|---|---|
| tested | The named tests prove it in simulation. |
| changed | Built in another form than the requirement or the specification says. The text must change in the final specification. |
| lab | Shown on the real board in the lab on 7 Dec 2026. The note names the picture of `docs/lab_results.md`. |
| PC | Proven by the tests of the C++ program in `pc/` (`make test`, 207 checks). |
| review | Proven by reading the code or a table. |
| done | Proven by a report or a tool run. |
| open | A run is still missing. |
| not built | There is no code for it. |
| not met | The design does not do what the requirement says. |
| not needed | The case cannot happen in this design. |
| dropped | Decided not to do it. |

## Summary

| First status word | Requirements |
|---|---|
| tested | 51 |
| review | 3 |
| done | 5 |
| open | 0 |
| lab | 9 |
| PC | 4 |
| not built | 6 |
| not met | 0 |
| not needed | 1 |
| dropped | 2 |
| all | 81 |

6 of the tested requirements are built in a changed form. 30 requirements
have a lab part (the word lab in the status). All 30 were run on the
board on 7 Dec. V01 and V06 were run in Vivado on the Linux PC of the
lab on 7 Dec. What was not
measured there is said in the note of the row and at the end of
`docs/lab_results.md`.

## General

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| G01 | Gravity from pendulum, FPGA and PC | tb_gcsg_top T3 | lab, PC | 7 Dec: g = 9.815 to 9.823 m/s2 with L = 2.763 m (pictures 01 to 14). Simulation shows the period on the line to the PC. |

## Sensor

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| S01 | Sensor signal synchronized before use | - | review | Two flip-flops in `src/sens_in_a.vhd`, process `sync_p`. The requirement asks for a check in the code. |
| S02 | State changes only after the debounce interval | tb_sens_in T2, T3, T4, T5 | tested | The test uses a limit of 10 clock periods; the real value is `deb_cycles_c` = 125 000 (1 ms). |
| S03 | Each interruption gives exactly one blocked phase | tb_sens_in T5, T6<br>tb_gcsg_top T3 | tested, lab | 7 Dec: 136 and 48 periods of the real pendulum, all between 3.332 s and 3.334 s (pictures 11, 13). The Vivado logic analyzer was not used. |
| S04 | Photodiode output converted to a digital signal | - | lab | 7 Dec: the light barrier board of the lab drives `sens_i`, the periods are measured (picture 01). Its level and polarity were not measured with the oscilloscope. |
| S05 | Light gate detects the passages at the bottom | - | lab | 7 Dec: as S04. No oscilloscope picture of the sensor signal. |

## Pendulum measurement

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| P01 | Full period, first to third passage | tb_per_meas T2, T3<br>tb_gcsg_top T3 | tested |  |
| P02 | Fixed time resolution (1 us) | tb_per_meas T2, T3 | tested | The test divides by 5 clock periods; the real divider is `us_div_c` = 125, read in `src/gcsg_pkg.vhd`. |
| P03 | No period before a full period was seen | tb_per_meas T1, T2, T4, T6 | tested |  |
| P04 | Timeout when no period ends within the maximum | tb_per_meas T5, T7, T8, T9<br>tb_gcsg_top T3 | tested, changed | T8: a period that is exactly the limit is reported as valid. The specification says it is a timeout. |
| P05 | A longer interval is never a valid shorter period | tb_per_meas T5, T7, T9 | tested |  |
| P06 | Periods sent to the PC | tb_tx_seq T2<br>tb_gcsg_top T3 | tested, lab | 7 Dec: the periods arrive at the PC (picture 01). No external logic analyzer was used. |
| P07 | Period reports resume after a timeout | tb_per_meas T6<br>tb_tx_seq T5 | tested |  |
| P08 | Timeouts sent to the PC | tb_tx_seq T5<br>tb_gcsg_top T3 | tested, lab | 7 Dec: the PC program counts 1 timeout in the first run (picture 11). No external logic analyzer was used. |

## PC software

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| PC01 | PC software in C++ | `make test` | PC | Folder `pc/`, C++17, built with `make`. Manual: `docs/GCSG_pc_manual.pdf`. |
| PC02 | g from L and T | test_gravity_calc T2, T4, T6 | PC, lab | 7 Dec: g from L = 2.763 m and the measured T (picture 01). |
| PC03 | Timeouts not used for g | test_gravity_calc T3 | PC | A timeout deletes the stored periods. |
| PC04 | g shown in m/s2 | - | PC, lab | 7 Dec: lines `T = 3.332862 s, g = 9.820 m/s2` (picture 01). |

## UART

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| U01 | Receiver at 9600 or 19200 baud | tb_baud_gen T3, T4, T5, T6<br>tb_uart_rx T2, T7<br>tb_uart_top T2, T4<br>tb_gcsg_top T4, T5 | tested, changed, lab | The rate is a bit of CTRL, not a generic as in the specification. 7 Dec: commands are answered at 9600 baud (pictures 01, 05) and at 19200 baud (picture 12). |
| U02 | Receiver decodes 8 data bits | tb_uart_rx T2, T3 | tested, lab | Two bytes, x"57" and x"A8": together every bit is read as '0' and as '1'. The specification planned all 256 values. 7 Dec: every command in the pictures is read correctly. |
| U03 | Receiver: no parity bit | tb_uart_rx T2, T3 | tested, lab | 7 Dec: the PC side is set to 8N1. |
| U04 | Receiver: one stop bit | tb_uart_rx T2, T3 | tested, lab | 7 Dec: as U03. |
| U05 | Frame with a wrong stop bit is discarded | tb_uart_rx T4 | tested | No valid pulse. There is no error output as in the specification (`frameErr_o`). |
| U06 | PC can tell the message types apart | tb_tx_seq T2, T3, T4, T5 | tested, PC, lab | FPGA side: first letter P, R, E, T, W. PC side: `pc/test/test_message_parser.cpp`. 7 Dec: periods, replies R and W and errors are told apart (pictures 01, 05, 12). |
| U07 | A message is sent completely before the next | tb_tx_seq T2, T5<br>tb_gcsg_top T3 | tested, lab | 7 Dec: 0 ignored lines in both runs, replies come between the periods (pictures 11, 13). |
| U08 | Transmitter at 9600 or 19200 baud | tb_uart_tx T2, T6<br>tb_gcsg_top T3, T4 | tested, changed, lab | As U01. The reply to a baud write comes at the new rate (tb_gcsg_top T4). 7 Dec: periods at 9600 and at 19200 baud (pictures 11, 13). |
| U09 | Transmitter sends 8 data bits | tb_uart_tx T2, T3 | tested, lab | 7 Dec: the PC program reads every message, 0 ignored lines (pictures 11, 13). |
| U10 | Transmitter: no parity bit | tb_uart_tx T2 | tested, lab | 7 Dec: the PC port is 8N1 (`pc/src/serial_port.cpp`). |
| U11 | Transmitter: one stop bit | tb_uart_tx T2, T3 | tested, lab | 7 Dec: as U10. |

## Commands

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| C01 | Registers writable from a terminal | tb_cmd_dec T2, T3<br>tb_gcsg_top T4, T6 | tested, lab | 7 Dec: `W0104`, `W0108`, `W010C`, `W0100`, `W0102` sent with `printf` from a terminal of the lab PC (pictures 05, 09, 11). |
| C02 | Registers readable from a terminal | tb_cmd_dec T3, T10<br>tb_gcsg_top T5 | tested, lab | 7 Dec: `R00` gives `0x47` (picture 01). |
| C03 | Setting changes only after the whole command is checked | tb_cmd_dec T2, T7 | tested |  |
| C04 | Value out of range is rejected, not cut | tb_cmd_dec T12, T13 | tested | CTRL is the only register that can be written, its range is x"00" to x"0F". A write with one of the bits 7 to 4 set gets E5 and nothing is written: W0110, W0180, W01A9 (T12). W00A9 gets E6, read only is checked before the range (T13). |
| C05 | Rejected command changes no setting | tb_cmd_dec T4, T5, T6, T8, T12<br>tb_gcsg_top T7 | tested |  |
| C06 | Unknown commands rejected | tb_cmd_dec T5, T7, T8 | tested | E1 for an unknown letter, E4 for an unknown address. |
| C07 | Valid command after a rejected one works | tb_cmd_dec T9, T10, T12 | tested |  |
| C08 | Success or error reply to each command | tb_cmd_dec T2<br>tb_tx_seq T3, T4, T5<br>tb_gcsg_top T4, T5, T6, T7 | tested, lab | 7 Dec: replies R, W and E on the PC (pictures 01, 05, 12). |
| C09 | Malformed commands rejected | tb_cmd_dec T5, T6, T11 | tested |  |
| C10 | Over-long commands rejected | tb_cmd_dec T4 | tested |  |

## Registers

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| R01 | Each register has its own address | tb_reg_file T1, T2, T3, T5 | tested | Two registers: ID at x"00", CTRL at x"01". |
| R02 | All parameters are stored in registers | - | review | Stored: baud rate, frequency, amplitude, stream bit. Debounce time, timeout limit and sample rate are constants in the package. |
| R03 | A write leaves other settings unchanged | tb_reg_file T5<br>tb_cmd_dec T8 | tested | There is one settings register, so the test is a write pulse at another address. |
| R04 | A setting holds its value | tb_reg_file T4 | tested |  |
| R05 | Defined reset value | tb_reg_file T1<br>tb_cmd_dec T1, T11 | tested |  |
| R06 | Reset wins over a write in the same clock period | tb_reg_file T6 | tested |  |
| R07 | Setting in several registers takes effect at once | - | not needed | No setting is wider than one register. |
| R08 | Value in several registers comes from one measurement | - | dropped | The period is not stored in registers (decision of 26 Nov). It is only sent as message P. |
| R09 | Each register is 8 bits wide | tb_reg_file T1, T3 | tested | CTRL stores 4 of its 8 bits; bits 7 to 4 read as '0'. |

## Sine generator

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| SG01 | Digital sine values | tb_sine_gen T2 | tested | 32 samples per period, against the numerical sine. |
| SG02 | Frequency set over UART | tb_sine_gen T4, T5<br>tb_gcsg_top T4 | tested, changed | One bit: 1 kHz or 2 kHz, not 0 to 10 Hz. |
| SG03 | Amplitude set over UART | tb_sine_gen T3, T5<br>tb_gcsg_top T6 | tested, changed | One bit: full or half, not 17 steps. No zero amplitude. |
| SG04 | Phase set over UART | - | dropped | Prof. Siggelkow said on 28 Nov that a phase change is not needed. |
| SG05 | Correct values after the wrap of a period | tb_sine_gen T2 | tested | After sample 31 comes sample 0. |
| SG06 | Generated values follow the registers | tb_gcsg_top T4, T6 | tested |  |

## Sine values to PC

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| ST01 | Sine values sent to the PC | - | not built | No message S. At 1 kHz the values do not fit on the line (960 bytes per second at 9600 baud). Open with Prof. Siggelkow. |
| ST02 | Each sent sine value is complete | - | not built | As ST01. |
| ST03 | Rate that the baud rate can carry | - | not built | As ST01. |
| ST04 | PC knows the time of each value | - | not built | As ST01. |
| ST05 | PC finds gaps in the values | - | not built | As ST01. |

## VGA

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| VG01 | Sine shown on a VGA monitor | tb_vga_image T2, T3, T4, T5, T8, T9<br>tb_gcsg_top T5, T8 | tested, changed, lab | The picture is drawn from the sine table and stands still. The specification has a memory of the last 640 samples. 7 Dec: monitor at the four settings of frequency and amplitude (pictures 02, 04, 07, 16). |
| VG02 | HSYNC with the timing of 640 x 480 | tb_vga_sync T3, T4, T8<br>tb_gcsg_top T2, T5 | tested, lab | 7 Dec: the monitor shows a picture that stands still (picture 02). HSYNC was not measured with the oscilloscope. |
| VG03 | Black outside the visible area | tb_vga_sync T2, T5<br>tb_vga_image T6, T7 | tested |  |
| VG04 | Display keeps updating without sine values on the UART | tb_gcsg_top T8 | tested | The picture does not use the UART at all. |
| VG05 | VSYNC with the timing of 640 x 480 | tb_vga_sync T6, T7, T8<br>tb_gcsg_top T5, T8 | tested, lab | 7 Dec: as VG02. VSYNC was not measured with the oscilloscope. |

## Optional extension

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| E01 | Sine follows the pendulum (optional) | - | not built | Allowed only after all other requirements are met. |

## Project constraints and verification plan

| ID | Requirement | Tests | Status | Note |
|---|---|---|---|---|
| V01 | Simulated in Vivado on Linux | - | done | 7 Dec: 14 of 14 testbenches, 2084 checks, Vivado 2024.2 on the Linux PC of the lab, Ubuntu 24.04 (`docs/vivado_results.md`, `docs/lab_export/`). Before that on 5 Dec on a Windows laptop. Sign-off done on 7 Dec. |
| V02 | Testbenches check themselves with assertions | - | review | Every check is one assertion with a counter. Each testbench ends with "Everything is fine: N checks passed". |
| V03 | Boundary values are tested | tb_sens_in T3, T4<br>tb_per_meas T7, T8, T9<br>tb_cmd_dec T4, T6, T12<br>tb_uart_rx T3, T5 | tested |  |
| V04 | UART input to sine values, blocks connected | tb_gcsg_top T4, T6 | tested |  |
| V05 | All testbenches rerun after every correction | - | done | `make` runs all 14. GitHub runs them at every push (`.github/workflows/ci.yml`). |
| V06 | Synthesized with Vivado on Linux | - | done | 7 Dec: 0 errors, 0 latches, with the pin file, on the Linux PC of the lab. Before that on 5 Dec on the Windows laptop. Sign-off done on 7 Dec. |
| V07 | Setup timing met | - | done | 5 Dec and 7 Dec: WNS +0.469 ns with `constr/gcsg.xdc` (`docs/vivado_results.md`). |
| V08 | UART reception checked on the board | - | lab | 7 Dec: commands at 9600 and 19200 baud are answered (pictures 01, 12, 14). |
| V09 | FPGA programmed through JTAG | - | lab | 7 Dec: `Programmed: xc7z010_1` in the Hardware Manager of the lab PC (picture 15). |
| V10 | Internal signals visible on the running board | - | lab | Optional. The design has test pins instead: `baud_tick_o` and `sine_value_o`. 7 Dec: bit 7 and bit 6 of `sine_value_o` on the oscilloscope (pictures 03, 06, 08, 10). |
| V13 | Simultaneous events are tested | tb_reg_file T6<br>tb_per_meas T7, T9<br>tb_tx_seq T5, T6<br>tb_baud_gen T7<br>tb_uart_tx T4 | tested |  |
| V14 | Sensor signal checked on the board | - | lab | 7 Dec: as S04. |
| V15 | VGA output checked on the board | - | lab | 7 Dec: pictures 02, 04, 07, 16. |
| V16 | UART input to the displayed sine, blocks connected | tb_gcsg_top T5, T8 | tested |  |
| V17 | Hold timing met | - | done | 5 Dec and 7 Dec: WHS +0.122 ns. As V07. |
| V18 | UART transmission checked on the board | - | lab | 7 Dec: periods and replies at 9600 and 19200 baud (pictures 11, 13). |

## Tests that no requirement names

24 of the 104 tests are not named above. All of them test the reset.
The requirements have no ID for the reset of the whole design: R05 and R06
are about the registers only. A requirement for the reset could be added
to the final specification.

| Testbench | Test | Title |
|---|---|---|
| tb_baud_gen | T1 | reset |
| tb_baud_gen | T2 | first baud tick after the reset |
| tb_baud_gen | T8 | 19200 baud after the reset |
| tb_gcsg_top | T1 | reset |
| tb_gcsg_top | T9 | reset in a run |
| tb_rst_sync | T1 | button held, reset must stay on |
| tb_rst_sync | T2 | release between two rising edges (20 and 28 ns) |
| tb_rst_sync | T3 | normal operation, no reset may appear |
| tb_rst_sync | T4 | short press between two rising edges (76 and 84 ns) |
| tb_rst_sync | T5 | short press at a falling edge |
| tb_sens_in | T1 | reset, beam free |
| tb_sine_gen | T1 | reset |
| tb_sine_gen | T6 | reset at E |
| tb_tx_seq | T1 | reset |
| tb_uart_rx | T1 | reset |
| tb_uart_rx | T6 | reset in a frame |
| tb_uart_top | T1 | reset |
| tb_uart_top | T3 | reset in a frame |
| tb_uart_tx | T1 | reset |
| tb_uart_tx | T5 | reset in a frame |
| tb_vga_image | T1 | reset |
| tb_vga_image | T10 | reset in a run |
| tb_vga_sync | T1 | reset |
| tb_vga_sync | T9 | reset in a run |
