/**
 * @file test_serial_port.cpp
 * @brief Self-checking test program of the serial port
 *
 * Every check counts as passed or failed, as in the VHDL testbenches. The
 * last line is "Everything is fine: N checks passed" or the number of
 * failed checks. The program returns an error when a check failed. The
 * counting and the last line are the job of test_check.
 *
 * The tests T21 to T25 check the serial port. T21 to T23 need no port. T24
 * and T25 make a port pair of their own, a pseudo terminal as the system
 * makes one for every terminal window. So they need no board and no cable.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include <array>
#include <cerrno>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>

#include <fcntl.h>
#include <termios.h>
#include <unistd.h>

#include "serial_port.h"
#include "test_check.h"

/******************************************************************************
 Constants
******************************************************************************/
/*
 * A number that open never gives. An input number that still holds it
 * after a call was not written.
 */
static constexpr int FD_UNTOUCHED = -2;

/* Name of an input that does not exist */
static constexpr char NAME_NO_INPUT[] = "test/no_such_input.txt";

/* Name of an input that is no terminal device, on Linux and on macOS */
static constexpr char NAME_NOT_A_PORT[] = "/dev/null";

/* A baud rate that a serial port can have and the FPGA does not, bit/s */
static constexpr uint32_t BAUD_RATE_NOT_OF_FPGA = 115200u;

/* Bytes of the message T as the FPGA sends it: T, CR, LF */
static constexpr std::size_t PORT_BYTE_COUNT = 3u;

/* Room for the bytes that the port test reads, more than it sends */
static constexpr std::size_t PORT_BUFFER_SIZE = 8u;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief Makes a port pair for a test of the serial port
 *
 * The pair is a pseudo terminal. One side has a name in /dev and is a
 * terminal device, like a serial port. Every byte that is written into the
 * other side arrives there, like bytes from the FPGA.
 *
 * @param[out] writer_fd    Number of the side that the test writes into.
 * @param[out] p_port_name  Name of the side that serial_port_open gets.
 *                          The text belongs to the system and stays valid
 *                          until the next pair is made.
 *
 * @return true: the pair is there. false: the system gave none, nothing
 *         is written and nothing is left open.
 */
static bool test_make_port_pair(int &writer_fd, const char *&p_port_name);

/**
 * @brief Opens a port of a pair and gives it 2 stop bits
 *
 * This is the state in which another program may have left a port. The
 * port must stay open until the test is over, on macOS a port that nobody
 * has open starts with new settings.
 *
 * @param[in]  p_port_name  Name from test_make_port_pair.
 * @param[out] other_fd     Number of the open port, for test_close.
 *                          Written when the return value is true.
 *
 * @return true: the port is open and its settings hold 2 stop bits.
 *         false: a call failed, nothing is left open.
 */
static bool test_leave_two_stop_bits(const char *p_port_name, int &other_fd);

/**
 * @brief Closes a number that the test itself has opened
 *
 * @param test_fd  Number from test_make_port_pair or
 *                 test_leave_two_stop_bits.
 */
static void test_close(int test_fd);

/**
 * @brief Checks 8N1, the modem lines and raw mode in settings: 10 checks
 *
 * @param settings  The settings of the port after serial_port_open, read
 *                  with tcgetattr.
 */
static void test_port_frame_and_mode(const struct termios &settings);

/**
 * @brief Sends T CR LF through a port pair: 1 check
 *
 * The check passes when exactly these three bytes arrive. The read ends
 * when three bytes are there or when a read gives no byte.
 *
 * @param writer_fd  Number of the side that the test writes into.
 * @param input_fd   Number of the port from serial_port_open.
 */
static void test_port_bytes(int writer_fd, int input_fd);

/**
 * @brief T21: an input that does not exist
 *
 * Does: gives serial_port_open the name test/no_such_input.txt.
 * Expects: ERR_OPEN, errno says "no such file", the input number is not
 * written.
 * Why: F1, the name is typed by the user. The program prints the reason
 * from errno, so it must still be the reason of the open.
 * Finds: an open whose result is not checked; a number written after an
 * error; errno changed on the way back.
 */
static void test_port_no_input();

/**
 * @brief T22: an input that is no terminal device
 *
 * Does: gives serial_port_open the name /dev/null with 9600 baud, then
 * closes the input.
 * Expects: NOT_A_PORT, a number of 0 or above, the close works.
 * Why: the replay file and the standard input from a pipe are no terminal
 * device. They must open without a setup, else level B is gone.
 * Finds: a setup that is tried on every input (the answer is ERR_SETUP); a
 * number that is not given to the caller.
 */
static void test_port_not_a_port();

/**
 * @brief T23: a baud rate that the FPGA does not have
 *
 * Does: gives serial_port_open the name /dev/null with 115200 baud.
 * Expects: ERR_BAUD, the input number is not written.
 * Why: F3, the module checks its own input. The rate is checked before
 * the open, so a wrong rate is found also when the input is no port.
 * Finds: a rate that is not checked or checked only for a port.
 */
static void test_port_wrong_baud();

/**
 * @brief T24: a serial port is set up at 19200 baud
 *
 * Does: makes a port pair and gives the port 2 stop bits. Gives its name
 * to serial_port_open with 19200 baud, reads the settings of the port and
 * sends T CR LF through the pair.
 * Expects: OK. Both baud rates are 19200. 8 data bits, no parity bit, 1
 * stop bit. The modem lines are not used. No lines are collected, nothing
 * is echoed, no byte is a signal, CR stays CR. A read waits for 1 byte
 * without a time limit. The three bytes arrive as they were sent.
 * Why: this is the setup the FPGA needs (8N1, gcsg_pkg.vhd), tested
 * without the board. A new port pair has 38400 baud on Linux and 9600 on
 * macOS, collects lines, echoes and turns CR into LF, so the checks can
 * fail. With CR turned into LF the message T would be followed by an empty
 * line. The 2 stop bits stand for a port that a terminal program has used
 * before: on Linux a port keeps its settings.
 * Finds: raw mode not set; a setting that is changed but never written to
 * the port; the baud rate not set; a frame that is left as it was; a read
 * that returns 0 without a byte, which the program takes as the end of the
 * input.
 */
static void test_port_setup();

/**
 * @brief T25: a serial port is set up at 9600 baud
 *
 * Does: makes a port pair and gives its name to serial_port_open with
 * 9600 baud.
 * Expects: OK, both baud rates are 9600.
 * Why: the rate is an argument of the program, 9600 after a reset of the
 * FPGA. T24 alone passes when the code always sets 19200.
 * Finds: one fixed rate for both arguments; the two rates swapped.
 */
static void test_port_baud_reset();

/******************************************************************************
 Function Definitions
******************************************************************************/
int main()
{
    test_port_no_input();
    test_port_not_a_port();
    test_port_wrong_baud();
    test_port_setup();
    test_port_baud_reset();

    /* The last line and the return value come from the check counter */
    return test_check_report();
}

static bool test_make_port_pair(int &writer_fd, const char *&p_port_name)
{
    bool is_made = false;

    /* F1: posix_openpt returns a number below 0 when it failed */
    const int new_fd = posix_openpt(O_RDWR | O_NOCTTY);

    if (new_fd >= 0)
    {
        /* The other side can be opened only after these two calls */
        if ((grantpt(new_fd) == 0) && (unlockpt(new_fd) == 0))
        {
            const char *const p_name = ptsname(new_fd);

            if (p_name != nullptr)
            {
                writer_fd = new_fd;
                p_port_name = p_name;
                is_made = true;
            }
        }

        if (!is_made)
        {
            test_close(new_fd);
        }
    }

    return is_made;
}

static bool test_leave_two_stop_bits(const char *p_port_name, int &other_fd)
{
    bool is_left = false;
    struct termios settings = {};

    /* F1: open returns a number below 0 when it failed */
    const int new_fd = open(p_port_name, O_RDWR | O_NOCTTY);

    if (new_fd >= 0)
    {
        if (tcgetattr(new_fd, &settings) == 0)
        {
            settings.c_cflag |= CSTOPB;

            /* Read back: the port really holds the bit before the test */
            if ((tcsetattr(new_fd, TCSANOW, &settings) == 0) &&
                (tcgetattr(new_fd, &settings) == 0) &&
                ((settings.c_cflag & CSTOPB) != 0u))
            {
                other_fd = new_fd;
                is_left = true;
            }
        }

        if (!is_left)
        {
            test_close(new_fd);
        }
    }

    return is_left;
}

static void test_close(int test_fd)
{
    /* F1: the number belongs to the test, its close changes no check */
    (void)close(test_fd);
}

static void test_port_frame_and_mode(const struct termios &settings)
{
    test_check((settings.c_cflag & CSIZE) == CS8, "T24: 8 data bits");
    test_check((settings.c_cflag & PARENB) == 0u, "T24: no parity bit");
    test_check((settings.c_cflag & CSTOPB) == 0u, "T24: 1 stop bit");
    test_check((settings.c_cflag & CLOCAL) != 0u,
               "T24: modem lines not used");
    test_check((settings.c_lflag & ICANON) == 0u,
               "T24: no lines collected");
    test_check((settings.c_lflag & ECHO) == 0u, "T24: no echo");
    test_check((settings.c_lflag & ISIG) == 0u, "T24: no signal bytes");
    test_check((settings.c_iflag & ICRNL) == 0u, "T24: CR stays CR");
    test_check(settings.c_cc[VMIN] == 1u, "T24: read waits for 1 byte");
    test_check(settings.c_cc[VTIME] == 0u, "T24: read has no time limit");
}

static void test_port_bytes(int writer_fd, int input_fd)
{
    const std::array<char, PORT_BYTE_COUNT> sent = {'T', '\r', '\n'};
    std::array<char, PORT_BUFFER_SIZE> received = {};
    std::size_t received_count = 0u;

    const ssize_t write_result = write(writer_fd, sent.data(), sent.size());

    /* Nothing is read when nothing was sent, the read would wait for ever */
    bool is_reading = (write_result == static_cast<ssize_t>(sent.size()));

    while (is_reading && (received_count < sent.size()))
    {
        /* B3: the read gets only the room that is left in the buffer */
        const ssize_t read_result =
            read(input_fd, &received[received_count],
                 received.size() - received_count);

        if (read_result > 0)
        {
            received_count += static_cast<std::size_t>(read_result);
        }
        else
        {
            is_reading = false;
        }
    }

    test_check((received_count == sent.size()) &&
                   (std::memcmp(received.data(), sent.data(), sent.size()) ==
                    0),
               "T24: T CR LF arrives unchanged");
}

static void test_port_no_input()
{
    int input_fd = FD_UNTOUCHED;

    const serial_status_t status =
        serial_port_open(NAME_NO_INPUT, SERIAL_BAUD_RATE_RESET, input_fd);

    /* errno is read first, a print of a failed check could change it */
    const int open_errno = errno;

    test_check(status == serial_status_t::ERR_OPEN,
               "T21: input that does not exist: status");
    test_check(open_errno == ENOENT,
               "T21: input that does not exist: errno");
    test_check(input_fd == FD_UNTOUCHED,
               "T21: input that does not exist: number not written");
}

static void test_port_not_a_port()
{
    int input_fd = FD_UNTOUCHED;

    test_check(serial_port_open(NAME_NOT_A_PORT, SERIAL_BAUD_RATE_RESET,
                                input_fd) == serial_status_t::NOT_A_PORT,
               "T22: /dev/null: status");
    test_check(input_fd >= 0, "T22: /dev/null: number written");
    test_check(close(input_fd) == 0, "T22: /dev/null: close");
}

static void test_port_wrong_baud()
{
    int input_fd = FD_UNTOUCHED;

    test_check(serial_port_open(NAME_NOT_A_PORT, BAUD_RATE_NOT_OF_FPGA,
                                input_fd) == serial_status_t::ERR_BAUD,
               "T23: 115200 baud: status");
    test_check(input_fd == FD_UNTOUCHED,
               "T23: 115200 baud: number not written");
}

static void test_port_setup()
{
    int writer_fd = FD_UNTOUCHED;
    const char *p_port_name = nullptr;
    const bool is_pair_made = test_make_port_pair(writer_fd, p_port_name);

    test_check(is_pair_made, "T24: port pair of the test");

    if (is_pair_made)
    {
        int other_fd = FD_UNTOUCHED;
        int input_fd = FD_UNTOUCHED;
        struct termios settings = {};

        test_check(test_leave_two_stop_bits(p_port_name, other_fd),
                   "T24: port starts with 2 stop bits");
        test_check(serial_port_open(p_port_name, SERIAL_BAUD_RATE_FAST,
                                    input_fd) == serial_status_t::OK,
                   "T24: status");
        test_check(tcgetattr(input_fd, &settings) == 0,
                   "T24: settings can be read");
        test_check(cfgetispeed(&settings) == B19200, "T24: input baud rate");
        test_check(cfgetospeed(&settings) == B19200,
                   "T24: output baud rate");
        test_port_frame_and_mode(settings);
        test_port_bytes(writer_fd, input_fd);
        test_check(close(input_fd) == 0, "T24: close");

        test_close(other_fd);
        test_close(writer_fd);
    }
}

static void test_port_baud_reset()
{
    int writer_fd = FD_UNTOUCHED;
    const char *p_port_name = nullptr;
    const bool is_pair_made = test_make_port_pair(writer_fd, p_port_name);

    test_check(is_pair_made, "T25: port pair of the test");

    if (is_pair_made)
    {
        int input_fd = FD_UNTOUCHED;
        struct termios settings = {};

        test_check(serial_port_open(p_port_name, SERIAL_BAUD_RATE_RESET,
                                    input_fd) == serial_status_t::OK,
                   "T25: status");
        test_check(tcgetattr(input_fd, &settings) == 0,
                   "T25: settings can be read");
        test_check(cfgetispeed(&settings) == B9600, "T25: input baud rate");
        test_check(cfgetospeed(&settings) == B9600, "T25: output baud rate");
        test_check(close(input_fd) == 0, "T25: close");

        test_close(writer_fd);
    }
}
