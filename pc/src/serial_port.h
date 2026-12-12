/**
 * @file serial_port.h
 * @brief Opens the input of the program and sets up a serial port
 *
 * The FPGA sends with 8 data bits, no parity bit and 1 stop bit (8N1), at
 * 9600 baud after a reset and at 19200 baud when bit 1 of CTRL is '1'
 * (gcsg_pkg.vhd, reg_file_a.vhd). The module opens the input for reading.
 * When the input is a serial port, it sets the port to raw mode, 8N1 and
 * the baud rate. A file and the standard input from a pipe are no terminal
 * device: they are opened and nothing is set up, so they can be replayed.
 * The caller reads the input with read and closes it with close.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#ifndef SERIAL_PORT_H
#define SERIAL_PORT_H

#include <cstdint>

/******************************************************************************
 Constants
******************************************************************************/
/** Baud rate of the FPGA after a reset, bit/s */
constexpr uint32_t SERIAL_BAUD_RATE_RESET = 9600u;
/**
 * Baud rate of the FPGA when bit 1 of CTRL is '1' (ctrl_baud_bit_c in
 * gcsg_pkg.vhd), bit/s
 */
constexpr uint32_t SERIAL_BAUD_RATE_FAST = 19200u;

/******************************************************************************
 Types
******************************************************************************/
/** @brief What serial_port_open answers */
enum class serial_status_t
{
    OK = 0,      /**< a serial port: it is open and set up */
    NOT_A_PORT,  /**< no serial port: it is open, nothing was set up */
    ERR_BAUD,    /**< the baud rate is not 9600 or 19200: nothing opened */
    ERR_OPEN,    /**< the input could not be opened, errno has the reason */
    ERR_SETUP,   /**< a call of the setup failed, errno has the reason */
    ERR_NOT_SET  /**< the port did not take 8N1 or the baud rate */
};

/******************************************************************************
 Function Declarations
******************************************************************************/
/**
 * @brief Open the input for reading, set up a serial port
 *
 * Given the name of a serial port, the function opens it and sets raw mode
 * (every byte arrives as it was sent, no echo), 8 data bits, no parity
 * bit, 1 stop bit and the baud rate. A read then waits until at least one
 * byte is there. Given any other name, for example a file or /dev/stdin
 * with a pipe behind it, the function only opens it. The terminal that the
 * program was started in is not set up either, so lines can still be
 * typed.
 *
 * @param[in]  p_name     Name of the port or the file, ends with a zero
 *                        character. /dev/ttyUSB0 on Linux, /dev/cu.* on
 *                        macOS.
 * @param[in]  baud_rate  SERIAL_BAUD_RATE_RESET or SERIAL_BAUD_RATE_FAST,
 *                        bit/s. Checked also when the input is no port.
 * @param[out] input_fd   Number of the open input, for read and close.
 *                        Written on OK and NOT_A_PORT, not written on an
 *                        error.
 *
 * @return OK: a serial port, open and set up. NOT_A_PORT: open, nothing
 *         set up. ERR_BAUD: wrong baud rate. ERR_OPEN: the open failed.
 *         ERR_SETUP: a call that reads or writes the settings failed.
 *         ERR_NOT_SET: the port has not taken 8N1 or the baud rate. After
 *         ERR_OPEN and ERR_SETUP errno holds the reason. After every error
 *         nothing is left open.
 *
 * @note The settings of the port are not put back at the end. Blocks only
 *       when the open of the system blocks (on macOS a port with the name
 *       /dev/tty.* waits for the carrier line). One thread only.
 */
serial_status_t serial_port_open(const char *p_name, uint32_t baud_rate,
                                 int &input_fd);

#endif /* SERIAL_PORT_H */