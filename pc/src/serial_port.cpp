/**
 * @file serial_port.cpp
 * @brief Implementation of the serial port
 *
 * Plain POSIX calls, no library: open for the input, isatty and tcgetpgrp
 * to find out what the input is, the termios calls for the settings. The
 * settings of the port are read, changed and written back, so everything
 * that this file does not name stays as the system has it. After the write
 * they are read once more: for the system a write is no error when only a
 * part of it worked. The public function is documented in serial_port.h.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include "serial_port.h"

#include <cerrno>

#include <fcntl.h>
#include <termios.h>
#include <unistd.h>

/******************************************************************************
 Constants
******************************************************************************/
/*
 * The input is only read. O_NOCTTY: a port that is opened must not become
 * the terminal that controls this program.
 */
static constexpr int OPEN_FLAGS = O_RDONLY | O_NOCTTY;

/* Answer of isatty for a terminal device, a serial port is one */
static constexpr int IS_TERMINAL = 1;

/*
 * Answer of tcgetpgrp for every input that is not the terminal the program
 * was started in
 */
static constexpr pid_t NOT_OWN_TERMINAL = -1;

/* Bits of c_cflag for the frame: data bits, parity bit, second stop bit */
static constexpr tcflag_t FRAME_MASK = CSIZE | PARENB | CSTOPB;

/* 8N1: 8 data bits, the bits for parity and for a second stop bit are 0 */
static constexpr tcflag_t FRAME_8N1 = CS8;

/* The receiver is on, and the modem lines of the port are not looked at */
static constexpr tcflag_t RECEIVER_ON = CREAD | CLOCAL;

/* A read waits until this many bytes are there */
static constexpr cc_t READ_BYTES_MIN = 1u;

/* Time limit of a read in 0.1 s, 0: no limit, the read waits */
static constexpr cc_t READ_TIME_LIMIT_NONE = 0u;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief Turn a baud rate into the value that the termios calls take
 *
 * @param[in]  baud_rate  Baud rate, bit/s.
 * @param[out] speed      B9600 or B19200. Not written when the return
 *                        value is false.
 *
 * @return true: the rate is 9600 or 19200. false: any other rate.
 */
static bool serial_port_speed(uint32_t baud_rate, speed_t &speed);

/**
 * @brief Say whether an open input is a serial port that must be set up
 *
 * A terminal device is a serial port, but the window that the program was
 * started in is one too. Raw mode in that window would switch off Ctrl+C
 * and the line end of the Enter key, so it is left as it is.
 *
 * @param input_fd  Number of the open input.
 *
 * @return true: a terminal device that is not the terminal of this
 *         program. false: a file, a pipe, or the terminal of this program.
 */
static bool serial_port_is_port(int input_fd);

/**
 * @brief Set an open serial port to raw mode, 8N1 and the baud rate
 *
 * @param input_fd  Number of the open port.
 * @param speed     B9600 or B19200, for both directions.
 *
 * @return OK: the port has the settings. ERR_SETUP: a call failed, errno
 *         holds the reason. ERR_NOT_SET: every call worked, but the port
 *         has another frame or another baud rate.
 */
static serial_status_t serial_port_setup(int input_fd, speed_t speed);

/**
 * @brief Read the settings of the port and compare them with the wanted
 *
 * @param input_fd  Number of the open port.
 * @param speed     The baud rate that was written, B9600 or B19200.
 *
 * @return OK: 8N1 and the baud rate in both directions. ERR_SETUP: the
 *         settings could not be read, errno holds the reason. ERR_NOT_SET:
 *         the frame or a baud rate is different.
 */
static serial_status_t serial_port_check(int input_fd, speed_t speed);

/**
 * @brief Close an input after an error and keep the reason of the error
 *
 * @param input_fd  Number of the open input.
 */
static void serial_port_drop(int input_fd);

/******************************************************************************
 Function Definitions
******************************************************************************/
serial_status_t serial_port_open(const char *p_name, uint32_t baud_rate,
                                 int &input_fd)
{
    serial_status_t status = serial_status_t::ERR_BAUD;

    /* The rate after a reset, serial_port_speed writes the wanted one */
    speed_t speed = B9600;

    /* F3: a wrong baud rate opens nothing */
    if (serial_port_speed(baud_rate, speed))
    {
        /* F1: open returns a number below 0 when it failed */
        const int new_fd = open(p_name, OPEN_FLAGS);

        if (new_fd < 0)
        {
            status = serial_status_t::ERR_OPEN;
        }
        else
        {
            if (serial_port_is_port(new_fd))
            {
                status = serial_port_setup(new_fd, speed);
            }
            else
            {
                /* A file, a pipe or the own terminal: it is read as it is */
                status = serial_status_t::NOT_A_PORT;
            }

            if ((status == serial_status_t::OK) ||
                (status == serial_status_t::NOT_A_PORT))
            {
                input_fd = new_fd;
            }
            else
            {
                /* The caller gets no number after an error, so it is closed */
                serial_port_drop(new_fd);
            }
        }
    }

    return status;
}

static bool serial_port_speed(uint32_t baud_rate, speed_t &speed)
{
    bool is_valid = true;

    switch (baud_rate)
    {
        case SERIAL_BAUD_RATE_RESET:
            speed = B9600;
            break;

        case SERIAL_BAUD_RATE_FAST:
            speed = B19200;
            break;

        default:
            /* F5: the FPGA has no other rate */
            is_valid = false;
            break;
    }

    return is_valid;
}

static bool serial_port_is_port(int input_fd)
{
    bool is_port = false;

    if (isatty(input_fd) == IS_TERMINAL)
    {
        /*
         * tcgetpgrp gives a process group only for the terminal that
         * controls this program. For a serial port it returns -1.
         */
        is_port = (tcgetpgrp(input_fd) == NOT_OWN_TERMINAL);
    }

    return is_port;
}

static serial_status_t serial_port_setup(int input_fd, speed_t speed)
{
    serial_status_t status = serial_status_t::ERR_SETUP;
    struct termios settings = {};

    /* F1: the termios calls with a return value give 0 when they worked */
    if (tcgetattr(input_fd, &settings) == 0)
    {
        /*
         * Raw mode: no collecting of lines, no echo back to the FPGA, no
         * byte is changed, dropped or taken as a command (CR stays CR)
         */
        cfmakeraw(&settings);

        /* 8N1 is written out, cfmakeraw does not touch the stop bits */
        settings.c_cflag &= ~FRAME_MASK;
        settings.c_cflag |= FRAME_8N1 | RECEIVER_ON;

        /*
         * A read waits for the first byte and has no time limit. With a
         * minimum of 0 it would return 0 without a byte, and the read loop
         * takes 0 as the end of the input.
         */
        settings.c_cc[VMIN] = READ_BYTES_MIN;
        settings.c_cc[VTIME] = READ_TIME_LIMIT_NONE;

        /* One UART: the same rate for receiving and for sending */
        const int input_result = cfsetispeed(&settings, speed);
        const int output_result = cfsetospeed(&settings, speed);

        /* TCSANOW: the port takes the settings at once */
        if ((input_result == 0) && (output_result == 0) &&
            (tcsetattr(input_fd, TCSANOW, &settings) == 0))
        {
            status = serial_port_check(input_fd, speed);
        }
    }

    return status;
}

static serial_status_t serial_port_check(int input_fd, speed_t speed)
{
    serial_status_t status = serial_status_t::ERR_SETUP;
    struct termios settings = {};

    /*
     * H1: tcsetattr reports success when it could make at least one of the
     * changes, so the settings are read back and compared
     */
    if (tcgetattr(input_fd, &settings) == 0)
    {
        const bool is_speed_set = (cfgetispeed(&settings) == speed) &&
                                  (cfgetospeed(&settings) == speed);
        const bool is_frame_set =
            ((settings.c_cflag & FRAME_MASK) == FRAME_8N1);

        if (is_speed_set && is_frame_set)
        {
            status = serial_status_t::OK;
        }
        else
        {
            status = serial_status_t::ERR_NOT_SET;
        }
    }

    return status;
}

static void serial_port_drop(int input_fd)
{
    /* close may write errno, the caller needs the reason of the setup */
    const int setup_errno = errno;

    /* F1: the error of the setup is the one that is reported */
    (void)close(input_fd);

    errno = setup_errno;
}