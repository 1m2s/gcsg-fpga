# Vivado: how to run the design

One script runs the whole flow: `scripts/run_gcsg.tcl`. Its commands
are typed into the Tcl Console of the Vivado window. This way ran on
5 Dec 2026 in Vivado 2024.2 on Windows, all steps PASS. On Linux the
commands are the same and only the path differs. On 7 Dec 2026 the
whole run was made in Vivado 2024.2 on the Ubuntu lab PC, all steps
PASS, and the board was programmed there (`docs/lab_results.md`). The
summary files of that run are in `docs/lab_export/`.

The numbers on this page are from the run on Windows; the run on
Linux gave the same numbers. The full results are in
`docs/vivado_results.md`.

## 1. What is needed

- The zip from the repo with `src/`, `tb/`, `constr/` and
  `scripts/` (made with `git archive`).
- Vivado with the part xc7z010clg400-1. This is the Zynq-7000 chip of
  the ZYBO.
- For section 7 only: the ZYBO, its USB cable, the UART adapter, the
  light gate and a multimeter.

## 2. Unpack

Unzip into a path without a space, for example `C:/gcsg_lab` or
`~/gcsg_lab`. The folder that holds `src`, `tb`, `constr` and
`scripts` is the run folder. On 5 Dec it was `C:/gcsg_lab/gcsg`.

## 3. Load the script

1. Open Vivado with its icon. On Linux type `vivado` in a terminal.
   If it is not found, type
   `source <Vivado folder>/settings64.sh` first.
2. Do not make a project by hand and do not choose a board. The
   script makes the project.
3. Click into the Tcl Console at the bottom and type:

```
cd C:/gcsg_lab/gcsg
source -notrace scripts/run_gcsg.tcl
```

What the two lines do:

- `cd` sets the working folder of the Tcl interpreter inside Vivado.
  The slashes go forward, also on Windows: in Tcl a backslash starts
  an escape sequence.
- `source` reads the file and runs its commands. With `-notrace`
  Vivado does not print every line of the file.

What the script does while it loads:

1. It counts the files: 29 in `src/*.vhd`, 14 in `tb/tb_*.vhd` and
   `constr/gcsg.xdc`. With another count it prints STOP and makes
   nothing.
2. It makes the project `gcsg` in the folder `vivado/` for the part
   xc7z010clg400-1. The design files go to the file set `sources_1`,
   the testbenches to `sim_1`, the constraint file to `constrs_1`.
   The top level is `gcsg_top_e`.
3. It sets the run time of the simulator to `-all`. So a simulation
   runs until the testbench stops its own clock.
4. It writes `export/RUN_INFO.txt` with the date, the Vivado version
   and the operating system.

If `vivado/gcsg.xpr` is there already, the project is opened as it
is. For a run from zero, delete the folder `vivado/` first.

The console must show:

```
Vivado 2024.2, mode gui, Windows NT 10.0 amd64
GCSG project ready: 29 design files, 14 testbenches, 1 constraint file.
```

Under it stands the list of the commands. They are used in the next
sections.

## 4. Run the whole flow

```
gcsg_all
```

It runs five steps in this order: simulation, synthesis,
implementation, bitstream, export check. It stops at the first step
that fails. The window does not react while a step runs. The whole
run took 8 minutes on 5 Dec.

Vivado may show a box such as "Implementation completed" with the
choice "Generate Bitstream". Press Cancel. The script does that step
itself.

### 4.1 Simulation

For each of the 14 testbenches the script sets the top of `sim_1`
and calls `launch_simulation`. Vivado then runs three programs:

- `xvhdl` compiles the VHDL files into the library `xil_defaultlib`.
- `xelab` joins the testbench and the design to one simulation
  program, the snapshot.
- `xsim` runs the snapshot until the testbench stops its clock.

Each testbench counts its checks and ends with the line "Everything
is fine: N checks passed". The script reads N from `simulate.log`
and compares it with its own list. The console shows:

```
PASS            tb_rst_sync_e   got 16         want 16
PASS            tb_cmd_dec_e    got 279        want 279
PASS            tb_gcsg_top_e   got 217        want 217
14 of 14 pass, 2084 checks
```

Here only 3 of the 14 lines are printed. The first word of a line is
the result:

| Word | Meaning |
|---|---|
| PASS | the testbench ended and N is the expected number |
| WRONG COUNT | it ended, but with another number of checks |
| FAILED | at least one check failed |
| NO RESULT LINE | the log has no result line |
| DID NOT RUN | Vivado could not compile or start it |

The logs are in `export/sim_logs/`, the table in
`export/SIM_SUMMARY.txt`. Time: about 2 minutes. `tb_gcsg_top` alone
needs 35 seconds, because it simulates 45.4 ms.

### 4.2 Synthesis

The script resets the run `synth_1`, starts it and waits. For a run
Vivado starts a second Vivado without a window, so the console shows
"Running vivado" and a long log.

Synthesis turns the VHDL into a netlist of cells of the chip: LUTs
(look-up tables for the logic), flip-flops and carry chains. It also
chooses the codes of the FSM states and prints them. From the
constraint file it uses the clock. The pin lines are for the next
step; Vivado says so in one INFO line.

At the end the script prints:

```
Status:            synth_design Complete!
Errors:            0   (must be 0)
Critical warnings: 0  (must be 0)
Warnings:          13
Latch messages:    0   (must be 0)
Register as Latch: 0   (must be 0)
Slice LUTs:        334
Slice Registers:   238
```

Some lines end with a number in brackets from the first run of
2 Dec, for comparison.

- The 13 warnings are known. Six port bits have no load:
  `pixel_count_i` bits 9 and 8 in vga_image and `write_data_i` bits
  7 to 4 in reg_file. Vivado prints each of them twice. The last one
  says that the design is too small for parallel synthesis.
- 0 latches means: every process without a clock gives each of its
  signals a value on every path.

Time: 75 seconds.

### 4.3 Implementation

The script starts the run `impl_1`. It has four parts:

- `opt_design` removes logic without effect.
- `place_design` gives every LUT and flip-flop a place in the chip.
  The pins are fixed by the constraint file.
- `phys_opt_design` improves slow paths. It is skipped when the
  timing is met already.
- `route_design` chooses the wires between the cells. It also
  repairs hold time with longer wires.

Then the script opens the implemented design and writes 13 reports
into `export/reports/`: timing, utilization, pins, design rules,
methodology, clock domain crossings, control sets, routing and
power. From them it prints:

```
WNS (setup):       0.469 ns   (must be 0 or above)
WHS (hold):        0.122 ns   (must be 0 or above)
Slice LUTs:        346
Slice Registers:   244
Register as Latch: 0   (must be 0)
Latch cells:       0   (must be 0)
Block RAM Tile:    0
DSPs:              0
Bonded IOB:        32
DRC NSTD-1:        0 times in drc.rpt
DRC UCIO-1:        0 times in drc.rpt
TIMING-18:         0
ASYNC_REG cells:   6   (must be 6)
```

What the lines mean:

- **WNS**, worst negative slack. Slack is the required time less the
  arrival time of a signal at a flip-flop. WNS is the smallest slack
  of all setup checks. 0 or above: every path fits into the clock
  period of 8 ns.
- **WHS**, worst hold slack. 0 or above: no signal changes too early
  after a rising edge.
- **Bonded IOB**: the pins in use. The top level has 32 port bits.
- **NSTD-1** would be a pin without an I/O standard, **UCIO-1** a
  port without a pin. Both 0: every port has its pin and LVCMOS33.
- **TIMING-18** would be a port without a timing rule.
- **ASYNC_REG cells**: the 6 flip-flops of the three synchronizers.
  The mark tells the placer to put the two flip-flops of a
  synchronizer next to each other.

Time: 2 minutes for the run, 1 minute for the reports.

### 4.4 Bitstream

The script runs `impl_1` again up to the step `write_bitstream`.
Vivado opens the routed design, runs the design rule check and
writes the file that is loaded into the chip. The console shows the
implementation log a second time, because it is the same log file.
The implementation does not run twice.

```
Status: write_bitstream Complete!
Written: C:/gcsg_lab/gcsg/export/bitstream/gcsg_top_e.bit
```

The file has 2 083 846 bytes. Time: 70 seconds.

### 4.5 Export check and table

The script checks that 8 files are in `export/` and prints "there:"
or "MISSING:" for each. Then comes the table:

```
step    result  checks  err  crit  latch   LUT    FF     WNS     WHS
--------------------------------------------------------------------
setup   PASS         -    -     -      -     -     -       -       -
sim     PASS      2084    -     -      -     -     -       -       -
synth   PASS         -    0     0      0   334   238       -       -
impl    PASS         -    0     0      0   346   244   0.469   0.122
bit     PASS         -    0     0      -     -     -       -       -
export  PASS         -    -     -      -     -     -       -       -

PASS: sim, synth, impl, bit, export
```

`err` are errors, `crit` critical warnings. The table is also in
`export/SUMMARY.txt`. The folder `export/` holds everything of the
run: logs, reports, the bitstream and the constraint file that was
used.

## 5. If a step fails

The last line names the step and the reason: `FAIL in step ...`.
The steps after it show NOT RUN.

- **setup**: files are missing. Unzip again. "another project is
  open": type `close_project`, then load the script again.
- **sim**: the line names the first bad testbench. Read
  `export/sim_logs/<testbench>.log`. WRONG COUNT: the files are
  older or newer than the list in the script.
- **synth**: read `export/logs/synth_runme.log`, search for
  `ERROR:` and `CRITICAL WARNING:`.
- **impl**: WNS or WHS below 0 is a timing fault. Read
  `export/reports/timing_summary.rpt`. For errors read
  `export/logs/impl_runme.log`.
- **bit**: read `export/logs/impl_runme.log`.
- **export**: the line names the missing file.
- **Tcl error**: the script itself is wrong. Copy the line.

Each step is also a command of its own: `gcsg_sim`, `gcsg_synth`,
`gcsg_impl`, `gcsg_bit`. After a fix, type the failed step and the
ones after it.

## 6. Look at the design in the window

After `PASS` the implemented design is open. These four views show
the result.

### 6.1 Schematic of the blocks

```
gcsg_pics
```

The script elaborates the design: Vivado reads the VHDL and builds
the structure, before any LUT is chosen. A tab opens with the top
level `gcsg_top_e`: the ten blocks are ten boxes with their port
names, joined by the signals of `gcsg_top_a`. The same picture is
written to `export/pics/gcsg_top_schematic.svg`. After it the
implemented design is the current design again.

### 6.2 Device

Menu Window, then Device. The view shows the chip from above: the
columns of slices, where the LUTs and flip-flops are, and the I/O
banks at the edges. The cells in use are marked. The design takes
120 of 4400 slices; all of them sit in the clock region X1Y1, next
to the pins of the banks 34 and 35.

### 6.3 Timing

```
report_timing_summary -name gcsg_timing
```

A tab `gcsg_timing` opens at the bottom. Its first page, Design
Timing Summary, shows:

| Field | Value | Meaning |
|---|---|---|
| WNS | 0.469 ns | smallest setup slack |
| TNS | 0.000 ns | sum of all negative setup slacks |
| WHS | 0.122 ns | smallest hold slack |
| WPWS | 3.500 ns | smallest pulse width slack of the clock |
| Endpoints | 626 | flip-flop inputs that were checked |

Under the fields stands "All user specified timing constraints are
met". In the list on the left, Intra-Clock Paths, `sys_clk_pin`,
Setup shows the paths one by one. The first is the longest: from
`vga_sync/pixel_count_s_reg[1]` to a copy of
`vga_image/green_s_reg[5]`, 7.408 ns through 9 logic levels.

### 6.4 Waveform of the top testbench

```
set_property top tb_gcsg_top_e [get_filesets sim_1]
launch_simulation
```

The first line makes `tb_gcsg_top_e` the testbench to simulate. The
second compiles, elaborates and runs it, as in 4.1, and opens the
wave window with the signals of the testbench. The run ends at
45 402 455 ns. The view then stands at the end of the run, where
nothing changes. Press the Zoom Fit button (four arrows) in the
toolbar of the wave window to see the whole run:

- `fpga_line_s`, 0 to 13.6 ms: the FPGA sends `P0000073` and `T` by
  itself, at 9600 baud.
- `pc_line_s`, from 13.63 ms: the command `W0106`. CTRL gets the
  baud bit and the frequency bit.
- `fpga_line_s` after it: the reply `W0106`, already at 19200 baud.
  The pulses are half as wide from here on.
- `pc_line_s`, from 23.50 ms: the command `R00`. The reply on
  `fpga_line_s` is `R0047`.
- `pc_line_s`, from 29.23 ms: the command `W010A`. The reply is
  `W010A`.
- `pc_line_s`, from 36.00 ms: the command `W0000`. The reply is
  `E6`: register 00 is read only.
- `vsync_pin_s`: two low pulses, one frame (16.8 ms) apart.
- `curve_count_s`: the running count of the curve pixels. It shows
  9550, 25450 and 31820, the three values the testbench checks.

To see single bits, press the left mouse button in the wave area,
drag to the right over the wanted time and let go. For the read
command and its reply the range is 23.4 ms to 29.3 ms.

Type `close_sim` when done.

## 7. Board

Not run yet. The board commands of the script are marked UNTESTED.

1. Board off. USB cable in the PROG/UART port. Mode jumper on JTAG.
   Board on.
2. Load the script as in section 3, then type `gcsg_program`. It
   prints "Sensor wire on JD only after the level is measured".
   Type `gcsg_program yes`. The script opens the hardware manager,
   finds the xc7z010 on JTAG and loads `gcsg_top_e.bit`.
3. The console shows "Programmed: xc7z010_1" and the DONE LED is on.
4. UART adapter on JE: its TX to JE1, its RX to JE2, GND to GND.
   Terminal: 9600 baud, 8N1, a command ends with CR. Send `R00`,
   the reply must be `R0047`.
5. Measure the level of the light gate wire: at most 3.3 V. Only
   then put it on JD1.
6. Upper row of JD or JE taken? Use the lower row pin in the
   comment of `constr/gcsg.xdc`, run `gcsg_all` and load again.

## 8. Other way: without the window

Not run yet. In a terminal in the run folder:

```
vivado -mode batch -source scripts/run_gcsg.tcl -tclargs all
```

It runs the same five steps, prints the same table and ends Vivado.
`sim`, `synth`, `impl` or `bit` in place of `all` runs one step.