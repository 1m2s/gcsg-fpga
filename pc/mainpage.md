# GCSG PC program: gravity from the pendulum periods

The FPGA times a pendulum and sends its messages over UART, all in ASCII,
each one ending with CR LF. This program reads the messages and prints one
line for each. From the pendulum length L and the mean T of the last two
periods it calculates \f$ g = \frac{4 \pi^2 L}{T^2} \f$. A timeout deletes
the stored periods. At the end the program prints how many messages of each
kind came.

Target: Linux and macOS, C++17.
Author: M.Sellami.

## Call

    gcsg_pc <length in m> <port or file> [9600 or 19200]
    gcsg_pc 0.56 /dev/ttyUSB0 9600

- length: from the pivot to the centre of mass of the bob, above 0 up to
  4.0 m.
- port or file: a serial port (/dev/ttyUSB0 on Linux, /dev/cu.* on macOS),
  a file or the standard input (/dev/stdin). A serial port is set to raw
  mode, 8N1 and the baud rate. A file is read as it is.
- baud rate: 9600 after a reset of the FPGA, 19200 when bit 1 of CTRL is
  '1'. Without it the program uses 9600.

The program reads the input until its end or until Ctrl+C.

## Modules

The bytes go through the modules in this order:

| Module             | Job                                                  |
|--------------------|------------------------------------------------------|
| serial_port.h      | Opens the input, sets up a serial port               |
| line_reader.h      | Collects the bytes into lines, removes CR and LF     |
| message_parser.h   | Says which message a line is (P, T, R, W, E), reads its values |
| gravity_calc.h     | Keeps the last two periods, calculates g             |
| main.cpp           | Checks the arguments, ties the modules together, prints |

## Make targets

Called in pc/:

| Target       | What it does                                        |
|--------------|-----------------------------------------------------|
| all          | build gcsg_pc and the test programs (default)       |
| test         | build the test programs and run them                |
| replay       | build gcsg_pc and run it with the replay file       |
| replay_file  | write test/replay_lines.txt again                   |
| doc          | build this PDF, copy it to docs/GCSG_pc_manual.pdf  |
| clean        | remove the folder build                             |
