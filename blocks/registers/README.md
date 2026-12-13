# Register block (UART-accessible configuration and status registers)

## Files

| Folder | File | Content |
|---|---|---|
| src | `regpkg_p.vhd` | Types, register map, reset values, ASCII/hex helper functions |
| src | `regfile_e.vhd` / `regfile_a.vhd` | 8 read/write registers + read multiplexer (RW and RO) |
| src | `regctrl_e.vhd` / `regctrl_a.vhd` | Command FSM: parses UART characters, writes registers, sends read replies |
| src | `regblock_e.vhd` / `regblock_a.vhd` | Top level of the block (regctrl + regfile) |
| tb | `regblock_tb.vhd` | Self-checking testbench (8 test groups, prints `ALL TESTS PASSED`) |
| doc | `register_table.tex` | Register table for the LaTeX specification |

Compile order: `regpkg_p` -> `regfile_e/a` -> `regctrl_e/a` -> `regblock_e/a` -> `regblock_tb`.

## Command protocol (8N1, typed in a terminal program)

| Command | Meaning | Reply |
|---|---|---|
| `W a h l` (e.g. `W3A5`) | write 0xA5 into register 0x3 | none |
| `R a` (e.g. `R3`) | read register 0x3 | two hex characters + CR LF, e.g. `A5\r\n` |

- `a`, `h`, `l` are hex characters `0-9`, `A-F` (or `a-f`); `w` and `r` work too.
- CR, LF and space between commands are ignored, so pressing Enter is fine.
- An invalid character, or a write to a read-only address (0x8..0xF), cancels the command and gives a 1-cycle pulse on `err_o` (can drive an LED).
- While a reply is being sent, received characters are ignored: the PC should wait for the reply.

## Register map (example: adapt it with your team)

| Addr | Name | Access | Reset | Description |
|---|---|---|---|---|
| 0x0 | CTRL | RW | 0x00 | bit0 SINE_EN, bit1 STREAM_EN (sine samples via UART), bit2 MEAS_START |
| 0x1 | FREQ_L | RW | 0x00 | sine phase increment, low byte |
| 0x2 | FREQ_H | RW | 0x01 | sine phase increment, high byte |
| 0x3 | AMPL | RW | 0x7F | sine amplitude |
| 0x4 | PHASE | RW | 0x00 | sine phase offset |
| 0x5-0x7 | - | RW | 0x00 | reserved |
| 0x8 | STATUS | RO | - | bit0 MEAS_BUSY, bit1 MEAS_VALID |
| 0x9-0xC | PERIOD_0..3 | RO | - | pendulum period (32-bit counter value, byte 0 = LSB) |
| 0xD | SINE_SAMPLE | RO | - | current sine sample |
| 0xE-0xF | - | RO | - | reserved |

Read-only values come in through the `ro_regs_i` port from the other blocks.

## Interfaces to the other blocks

- **UART RX**: `rx_data_i` + `rx_valid_i` (1-cycle strobe per received byte).
- **UART TX**: `tx_start_o` (1-cycle strobe, only while `tx_busy_i = '0'`) + `tx_data_o`.
  The TX must raise `tx_busy_i` in the clock cycle after `tx_start_o` and hold it until the byte is sent.
- **Sine generator / measurement**: `rw_regs_o(i)` = register i, `ro_regs_i(i)` = register 0x8 + i.
- Reset `rst_i` is asynchronous and active high (reset while `rst_i = '1'`). In the FPGA top level, synchronise its release to the clock.

## Running the testbench in Vivado

1. Add `src/*.vhd` as design sources and `tb/regblock_tb.vhd` as a simulation source.
2. Set `regblock_tb` as the simulation top.
3. Run Behavioral Simulation, then type `run all` in the Tcl console (the default 1000 ns is too short; the test needs about 28.5 us).
4. The Tcl console must show `=== ALL TESTS PASSED ===`.

Tested here with GHDL 4.1 (VHDL-93 and VHDL-2008): all checks pass. Four deliberately broken versions of the design were each caught by the testbench.
