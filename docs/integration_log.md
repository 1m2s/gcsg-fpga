# Integration log: whole group design (13 Dec 2026)

GCSG project, group 2. Top: M. Sellami. Branch
`team-project-integrated`. It starts from `team-project-top` and adds
what was missing, so that the whole system can be built: every block,
the top level, the constraint file, the testbenches.

No file under `blocks/` is changed. Every fault below is closed outside
the delivered blocks: by a wire in the top level, by the block
`per_hold`, or by a block of M. Sellami's own design (branch `main`).

## 1. Blocks

| Block | Owner | In this branch |
|---|---|---|
| Reset synchronizer | M. Sellami (Top) | `src/rst_sync_e/_a.vhd` |
| DataPath | A. Karki | `blocks/datapath/`, as delivered |
| UART | P. Princejot | `blocks/uart/`, as delivered |
| Registers | S. Puthur Jose | `blocks/registers/`, as delivered |
| Period hold | M. Sellami (new, 13 Dec) | `src/per_hold_e/_a.vhd`, closes F2 and F5 |
| SineGen | B. Sandhya Deep | not delivered: `src/sine_gen_e/_a.vhd` of `main` |
| VGA | R. Rehman | not delivered: `src/vga_sync_e/_a.vhd` of `main` |
| Image | B. Rijal | not delivered: `src/vga_image_e/_a.vhd` of `main` |

## 2. Faults at the interfaces

A fault here is a signal that one block needs and no other block
gives. The logic inside a block is not judged.

| # | Blocks | Fault | Without a fix | What was done |
|---|---|---|---|---|
| F1 | UART, DataPath | The UART takes its bytes "from DataPath" (`ascii_i`, `start_tx_i`) and gives `tx_ready_o` "to DataPath" (README.txt of the UART). The DataPath has only `period_o` (32 bits) and `latch_o`: no byte, no start pulse, no input for `tx_ready_o`. The block that sends the digits one by one is in no delivery | The period never reaches the PC, `tx_o` stays '1' | The Registers drive the transmitter (`tx_data_o`, `tx_start_o`). The PC reads the period from the registers 0x9 to 0xC |
| F2 | DataPath, Registers | `period_o` is the running count. It is a period only in the one clock period of `latch_o`, then the count is cleared. The Registers read PERIOD_0 to PERIOD_3 at any time, one byte per command | The PC reads four bytes of four different counts | New block `per_hold`: stores `period_o` at `latch_o` |
| F3 | Registers, UART | The Registers need `tx_busy_i`, a level: '1' from the clock period after `tx_start_o` until the byte is sent. The UART has no busy output, only `tx_ready_o`, one pulse after the stop bit | With `tx_busy_i` at '0' a reply stops after its first character | `tx_ready_o` is on `tx_busy_i`. The FSM of the Registers waits for one '1' after each start, the pulse gives it. Each character of a reply is followed by one idle bit time |
| F4 | UART, Registers | The UART takes its baud rate bit from "reg09_o(0)" (README.txt of the UART). The Registers have no such output: 0x9 is the read-only PERIOD_0, and no register bit is named for the baud rate | The baud rate cannot be changed, 9600 baud only | Bit 1 of CTRL (register 0x0) is on `reg_bit_i` |
| F5 | Registers, DataPath | STATUS has MEAS_BUSY (bit 0) and MEAS_VALID (bit 1). The DataPath gives neither: no busy output, and `latch_o` is a pulse | STATUS is always 0 | MEAS_VALID comes from `per_hold`: '1' when a period is stored. MEAS_BUSY stays '0' |
| F6 | Registers, DataPath, SineGen | The register map has SINE_EN, STREAM_EN, MEAS_START, FREQ_L, FREQ_H, AMPL, PHASE. No block has an input for them: the DataPath has no start input, the sine generator takes one bit for the frequency and one for the amplitude | A write to these registers changes nothing | Bit 2 of CTRL is the frequency and bit 3 the amplitude of `sine_gen` and `vga_image`. The registers 0x1 to 0x7 are stored and can be read, they have no reader |
| F7 | Registers | `err_o` is one clock period long (8 ns). The README of the Registers gives an LED as its use | The pulse cannot be seen on an LED | `err_o` is a top port on a Pmod pin for the oscilloscope (`constr/gcsg.xdc`) |
| F8 | SineGen, VGA, Image | Not delivered until 13 Dec | No sine, no picture | The three blocks of `main`, not changed |

## 3. CTRL as it is used here

CTRL is the register 0x0 of the Registers block, reset value 0x00.

| Bit | Use | '0' | '1' |
|---|---|---|---|
| 1 | baud rate of the UART | 9600 | 19200 |
| 2 | frequency of the sine and of the picture | 1 kHz | 2 kHz |
| 3 | amplitude of the sine and of the picture | full | half |

These are the bit numbers of CTRL in the design on `main`. The README
of the Registers names bit 0 SINE_EN, bit 1 STREAM_EN and bit 2
MEAS_START as an example ("adapt it with your team"); no block reads
these three.

Examples at a terminal: `W006` sets 19200 baud and 2 kHz, `R0` reads
CTRL, `R8` reads STATUS (`02`: a period is stored), `R9`, `RA`, `RB`,
`RC` read the period, lowest byte first (`99`, `47`, `00`, `00` is
4799 microseconds).

## 4. Open

| Point | State |
|---|---|
| SINE_SAMPLE (0xD) | constant 0. `sine_value_o` is an output of the top level and the top level has no signal assignment, so it cannot go to the Registers too |
| MEAS_BUSY | '0', see F5 |
| Period sent without a command | not there, see F1. The PC must ask |
| Vivado | not run. `scripts/run_gcsg.tcl` and `constr/gcsg.xdc` are changed for this branch and marked. The pin of `err_o` and the names of four synchronizer cells must be checked in the lab |

## 5. Seen, not changed

These points are logic inside a delivered block. They are listed so
that nobody looks for them in the top level.

- DataPath: three passages 2.4 ms apart give 4799, not 4800.
- DataPath: every level of `sensor_i` must last 1 ms. No timeout.
- Registers: a write gets no reply. A character that comes during a
  reply is ignored.
- Registers: the README calls the period a "32-bit counter value", the
  DataPath gives 8 BCD digits. The reply shows the digits as they are.
- Registers: three warnings "metavalue detected" at 0 ns in a
  simulation (`regfile_a.vhd`, line 32), before the first rising edge.
- Testbenches of the deliveries: `tb_datapath_top` has no check and
  does not end. `regblock_tb` runs at 50 MHz with its own model of the
  transmitter.

## 6. What was run

GHDL 4.1.0, VHDL-93 and VHDL-2008, 13 Dec 2026.

| Testbench | Result |
|---|---|
| `tb_gcsg_top` (whole system at the pins) | 330 checks passed, ends at 76 507 757 ns |
| `tb_per_hold` | 26 checks passed |
| `tb_rst_sync`, `tb_sine_gen`, `tb_vga_sync`, `tb_vga_image` (from `main`) | 16, 61, 126, 132 checks passed |
| `regblock_tb` (delivery) | "ALL TESTS PASSED" |
| `ghdl --synth gcsg_top_e` | no error |
