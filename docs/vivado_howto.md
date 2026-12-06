# Vivado in the lab: how to

One script does the whole flow without the window:
`scripts/run_gcsg.tcl`. On 5 Dec it ran in the Vivado window
(`gcsg_all`, all PASS). This batch command is not run in Vivado
yet: read the result lines carefully the first time.

## 1. Bring

- The zip on the flash drive: `src/`, `tb/`, `constr/`,
  `scripts/` (made with `git archive`, see the commit notes).
- The ZYBO, its USB cable, the UART adapter, the light gate,
  the multimeter.
- This page on the phone.

## 2. Start

Unzip into a folder, e.g. `~/gcsg` or `C:\gcsg`. Better a path
without a space. Open a terminal in that folder.

If `vivado` is not found:

- Linux: `source <Vivado folder>/settings64.sh`
- Windows: run `<Vivado folder>\settings64.bat` in `cmd`

## 3. The one command

```
vivado -mode batch -source scripts/run_gcsg.tcl -tclargs all
```

It runs sim, synth, impl, bit, export, in this order. It stops
at the first step that fails and ends with a table.

One step alone: put `sim`, `synth`, `impl` or `bit` in place of
`all`.

The project goes to `vivado/`, the results to `export/`, both
in the unzipped folder.

## 4. What the table must show

```
setup   PASS
sim     PASS   2084 checks
synth   PASS   err 0, crit 0, latch 0
impl    PASS   err 0, crit 0, latch 0,
               WNS 0 or above, WHS 0 or above
bit     PASS   err 0, crit 0
export  PASS
PASS: sim, synth, impl, bit, export
```

Exit code 0: `echo $?` (Linux) or `echo %errorlevel%`
(Windows `cmd`).

Write down LUT, FF, WNS, WHS. They go into
`docs/vivado_results.md` at home.

The table is also in `export/SUMMARY.txt`. The Vivado version
and the system are in `export/RUN_INFO.txt`.

## 5. If a step fails

The last line says the step and why: `FAIL in step ...`.
Take a photo of it.

- **setup**: files missing. Unzip again. "another project is
  open": close Vivado and start again.
- **sim**: the line names the first bad testbench. Read
  `export/sim_logs/<testbench>.log`. WRONG COUNT: the zip is
  older or newer than the counts in the script. Check with
  `make` at home.
- **synth**: read `export/logs/synth_runme.log`, search for
  `ERROR:` and `CRITICAL WARNING:`.
- **impl**: WNS or WHS below 0 is a timing fault: read
  `export/reports/timing_summary.rpt`. Errors: read
  `export/logs/impl_runme.log`.
- **bit**: read `export/logs/impl_runme.log`.
- **export**: the line names the missing file.
- **Tcl error**: the script itself is wrong. Copy the line.
- A Vivado tool fails on a path with a space: move the folder
  to a path without a space, run again.

After a fix, run only that step and the ones after it, e.g.
`-tclargs impl`, then `-tclargs bit`.

Bring home the whole `export/` folder in every case.

## 6. Pictures

These need the window:

```
vivado -mode gui
```

In the Tcl Console:

```
source <folder>/scripts/run_gcsg.tcl
gcsg_pics
```

It writes the schematic of gcsg_top_e to
`export/pics/gcsg_top_schematic.svg` (or `.pdf`). Then it opens
the implemented design. Take these by hand, save in
`export/pics/`:

1. `device_view.png`: tab Device (else Window > Device).
2. `timing_summary.png`: tab gcsg_timing, Design Timing
   Summary.
3. `wave_gcsg_top.png`: type
   `set_property top tb_gcsg_top_e [get_filesets sim_1]`,
   then `launch_simulation`. Zoom to 23.4 ms ... 29.3 ms:
   command `R00` on `pc_line_s`, reply `R0047` on
   `fpga_line_s`.

## 7. Board

1. Board off. USB cable in the PROG/UART port. Mode jumper on
   JTAG. Board on.
2. Load the bitstream:
   ```
   vivado -mode tcl -source scripts/run_gcsg.tcl -tclargs program
   ```
   It prints "Sensor wire on JD only after the level is
   measured". Type `yes`. (In the window: `gcsg_program`, then
   `gcsg_program yes`.)
3. "Programmed: xc7z010_1" and the DONE LED is on. Type
   `exit` to leave Vivado.
4. UART adapter on JE: its TX to JE1, its RX to JE2, GND to
   GND. Terminal: 9600 baud, 8N1, a command ends with CR.
   Send `R00`, the reply must be `R0047`.
5. Measure the level of the light gate wire: at most 3.3 V.
   Only then put it on JD1.
6. Upper row of JD or JE taken? Use the lower row pin in the
   comment of `constr/gcsg.xdc`, then run `-tclargs all` and
   load again.
