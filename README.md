# GCSG: Gravity Calculator and Sine Generator

VHDL design for the Digilent Zybo (xc7z010, 125 MHz clock). A light
gate times a pendulum and the FPGA sends the period to the PC over
UART. A C++ program on the PC calculates the gravity from it. The PC
sets the sine generator through registers, and the sine is shown on a
VGA monitor.

RWU Weingarten, Digital Circuit Design, Prof. Siggelkow, winter
semester 2026/27. Author: Mohamed Sellami.

**State: finished.** Simulated, synthesized, implemented and run on
the board in the lab on 7 Dec 2026.

| | |
|---|---|
| ![Sine on the monitor](docs/img/lab/02_vga_1khz_full.jpg) | ![Periods and g on the PC](docs/img/lab/01_terminal_read_id_r00.jpg) |
| The sine on the VGA monitor, 1 kHz, full amplitude | The PC program: periods, g and the reply to `R00` |

## Results

| What | Result | Page |
|---|---|---|
| Gravity on the board | $g$ = 9.815 to 9.823 m/s² with $L = 2.763\ \text{m}$, $T \approx 3.333\ \text{s}$ | [docs/lab_results.md](docs/lab_results.md) |
| Simulation | 14 of 14 testbenches, 104 tests, 2084 checks, 0 failed | [docs/vivado_results.md](docs/vivado_results.md) |
| Synthesis | 334 LUTs, 238 flip-flops, 0 latches, 0 errors | [docs/vivado_results.md](docs/vivado_results.md) |
| Implementation | 346 LUTs (1.97 %), 244 flip-flops (0.69 %), 32 pins | [docs/vivado_results.md](docs/vivado_results.md) |
| Timing | met: setup slack +0.469 ns, hold slack +0.122 ns at 8 ns | [docs/vivado_results.md](docs/vivado_results.md) |
| Code coverage | every statement, branch and FSM state is run | [docs/coverage.md](docs/coverage.md) |
| Requirements | 81, each with its test or its status | [docs/traceability.md](docs/traceability.md) |
| PC program | 4 test programs, 207 checks, 0 failed | [pc/](pc/) |

The gravity comes from

$$g = \frac{4\pi^2 L}{T^2}$$

## The design

`gcsg_top_e` has 10 instances and no logic of its own.

![Schematic of gcsg_top_e](docs/img/gcsg_top_schematic.svg)

| Block | Does |
|---|---|
| `rst_sync` | Reset from the button: acts at once, released at a rising edge |
| `sens_in` | Light gate: two flip-flop synchronizer and 1 ms debounce |
| `per_meas` | Period in microseconds as 7 BCD digits, timeout after 4 s |
| `uart_top` | `baud_gen`, `uart_rx`, `uart_tx`: 8N1 at 9600 or 19200 baud |
| `cmd_dec` | Checks a command from the PC, writes or reads a register |
| `reg_file` | The registers ID and CTRL |
| `tx_seq` | Builds the messages to the PC, one after the other |
| `sine_gen` | Sine from a table of 32 values, 1 kHz or 2 kHz, full or half |
| `vga_sync` | HSYNC, VSYNC and the pixel count of 640 x 480 |
| `vga_image` | The picture of the sine and its axis |

The pages of all blocks are in
[docs/GCSG_design_manual.pdf](docs/GCSG_design_manual.pdf).

### Registers

| Address | Name | Access | Content |
|---|---|---|---|
| `0x00` | ID | read | `0x47`, the character G |
| `0x01` | CTRL | read, write | bit 0 STREAM (stored, not used), bit 1 baud rate ('0' = 9600, '1' = 19200), bit 2 frequency ('0' = 1 kHz, '1' = 2 kHz), bit 3 amplitude ('0' = full, '1' = half) |

### Commands and messages

All in ASCII. A command ends with CR. A message ends with CR LF. The
letters and the hexadecimal digits of a command may be lower case.

| PC to FPGA | Meaning | Reply |
|---|---|---|
| `R00` | read register `0x00` | `R0047` |
| `W0104` | write `0x04` to register `0x01` | `W0104` |
| a wrong command | nothing is written | `E` and one digit |

| FPGA to PC | Meaning |
|---|---|
| `P` and 7 digits | one period in microseconds |
| `T` | timeout, no period ended within 4 s |
| `R`, `W` | reply to a command |
| `E1` to `E6` | unknown letter, wrong length or digit, too long, no such register, value out of range, read only |

## Folders

| Folder | Content |
|---|---|
| `src/` | The design: `gcsg_pkg.vhd` and one `_e.vhd` and `_a.vhd` per block |
| `tb/` | 14 self-checking testbenches, `tb_<block>.vhd` |
| `constr/` | `gcsg.xdc`: clock, 32 pins and timing exceptions for the Zybo |
| `scripts/` | `run_gcsg.tcl`: the whole Vivado flow |
| `pc/` | The PC program in C++17 with its tests |
| `docs/` | Results, manuals and pictures |
| `sim/` | Empty. Generated files go here and are not in git |

## How to run

Simulation with nvc, in the top folder:

```
make             # all 14 testbenches
make tb_per_meas # one testbench
make cover       # all testbenches with code coverage
```

GitHub runs all testbenches with GHDL at every push
(`.github/workflows/ci.yml`).

Vivado, in the Tcl Console of the Vivado window, in the folder that
holds `src`, `tb`, `constr` and `scripts`:

```
source -notrace scripts/run_gcsg.tcl
gcsg_all
```

`gcsg_all` runs simulation, synthesis, implementation and bitstream
and prints one table. Every step is explained in
[docs/vivado_howto.md](docs/vivado_howto.md).

PC program, in `pc/`:

```
make
make test
./build/gcsg_pc 2.763 /dev/ttyUSB0
```

The first word is the pendulum length in m, the second the serial
port, a third one may be `19200`. A command is sent from a second
terminal:

```
printf 'W0104\r' > /dev/ttyUSB0
```

## Documents

| File | Content |
|---|---|
| [docs/lab_results.md](docs/lab_results.md) | The run on the board, with 16 pictures |
| [docs/vivado_results.md](docs/vivado_results.md) | Simulation, synthesis, implementation and timing in Vivado |
| [docs/vivado_howto.md](docs/vivado_howto.md) | The Vivado flow step by step |
| [docs/traceability.md](docs/traceability.md) | Requirement, test and status |
| [docs/coverage.md](docs/coverage.md) | Code coverage per testbench |
| [docs/GCSG_design_manual.pdf](docs/GCSG_design_manual.pdf) | Design manual of the VHDL blocks (Doxygen) |
| [docs/GCSG_pc_manual.pdf](docs/GCSG_pc_manual.pdf) | Manual of the PC program (Doxygen) |

## Branches

| Branch | Content |
|---|---|
| `main` | The finished project, the same as `top` |
| `top` | The whole personal design. Each block was built on its own branch (`rst-sync` to `vga-disp`, `pc-program`, ...) and merged here |
| `team-project-top` | The group duty as Top: the top level that connects the blocks of the teammates. It is separate and is never merged with `main` or `top`, because it uses the same names (`gcsg_top_e`, `gcsg_pkg`) |

## Not built

- Sine values to the PC (requirements ST01 to ST05, dropped). The
  STREAM bit is stored and used by nothing.
- Phase of the sine (SG04, dropped).
- Sine that follows the pendulum (E01, optional).
