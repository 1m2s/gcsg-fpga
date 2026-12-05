/**
 * @file test_gcsg_pc.cpp
 * @brief Self-checking test program of the PC program
 *
 * Every check counts as passed or failed, as in the VHDL testbenches. The
 * last line is "Everything is fine: N checks passed" or the number of
 * failed checks. The program returns an error when a check failed.
 *
 * The tests T1 to T7 run in this order on the one state of gravity_calc.
 * T2 to T5 are one measurement: each of them goes on where the test before
 * it stopped. T6 starts again with a new length, T7 goes on after T6.
 *
 * The tests T8 to T15 check the message parser. It keeps no state, so each
 * line is checked alone.
 *
 * The tests T16 to T20 run in this order on the one state of line_reader.
 * Each of them ends with a whole line, so the next test starts with an
 * empty line.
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
#include <cinttypes>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include <fcntl.h>
#include <termios.h>
#include <unistd.h>

#include "gravity_calc.h"
#include "line_reader.h"
#include "message_parser.h"
#include "serial_port.h"

/******************************************************************************
 Constants
******************************************************************************/
/* Length of the example in the specification, m */
static constexpr double LENGTH_EXAMPLE_M = 0.56;

/* A period in s may differ by this much: far below 1 us */
static constexpr double PERIOD_TOLERANCE_S = 1.0e-9;

/* g may differ by this much from a value with 3 decimals: it prints equal */
static constexpr double GRAVITY_PRINT_TOLERANCE_M_S2 = 0.0005;

/* g may differ by this much from a value that is known exactly */
static constexpr double GRAVITY_EXACT_TOLERANCE_M_S2 = 1.0e-9;

/* pi^2 with 17 digits: g for L = 1 m and T = 2 s */
static constexpr double PI_SQUARED = 9.8696044010893586;

/* A value that the module never writes, to see that a result is untouched */
static constexpr double UNTOUCHED = -1.0;

/*
 * Values that no line of the parser tests gives. A value that is still so
 * after a call was not written.
 */
static constexpr message_values_t VALUES_UNTOUCHED = {UINT32_MAX, UINT8_MAX,
                                                      UINT8_MAX, UINT8_MAX};

/* Characters of the text of one line check, with the zero character */
static constexpr std::size_t CHECK_TEXT_SIZE = 64u;

/*
 * A character that no line of the line collector tests holds and a length
 * that no line has. A line that still holds them after a call was not
 * written.
 */
static constexpr char LINE_UNTOUCHED_CHARACTER = '#';
static constexpr std::size_t LINE_UNTOUCHED_LENGTH = SIZE_MAX;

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
 Private Data
******************************************************************************/
/* Passed and failed checks. Written by test_check, read by main. */
static uint32_t s_pass_count = 0u;
static uint32_t s_fail_count = 0u;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief One check: counts it and prints the message when it failed
 *
 * @param is_ok      true when the checked thing is as expected.
 * @param p_message  Text that names the test and the checked thing.
 */
static void test_check(bool is_ok, const char *p_message);

/**
 * @brief One check of a number with decimals
 *
 * Passes when value is not further than tolerance from expected. A value
 * that is "not a number" fails.
 *
 * @param value      The number from the module.
 * @param expected   The number it must be.
 * @param tolerance  Allowed difference, 0.0 or above, same unit.
 * @param p_message  Text that names the test and the checked thing.
 */
static void test_check_near(double value, double expected, double tolerance,
                            const char *p_message);

/**
 * @brief One check on a line, its text is put together from three parts
 *
 * The text of a failed check is: test: line "line": thing.
 *
 * @param is_ok    true when the checked thing is as expected.
 * @param p_test   Name of the test, for example T8.
 * @param p_line   The line that was given to the parser, or the name of the
 *                 bytes that were given to the line collector.
 * @param p_thing  The checked thing, for example type.
 */
static void test_check_line(bool is_ok, const char *p_test,
                            const char *p_line, const char *p_thing);

/**
 * @brief Gives the parser a line that is a message: 5 checks
 *
 * The values hold VALUES_UNTOUCHED before the call. One check for the type
 * and one for each of the four values.
 *
 * @param p_test         Name of the test.
 * @param p_line         The line, ends with a zero character. The parser
 *                       gets it without the zero character.
 * @param expected_type  The message it must be.
 * @param expected       The four values it must give.
 */
static void test_valid_line(const char *p_test, const char *p_line,
                            message_type_t expected_type,
                            const message_values_t &expected);

/**
 * @brief Gives the parser a line that is no message: 2 checks
 *
 * The values hold VALUES_UNTOUCHED before the call. One check that the
 * type is NOT_VALID and one that all four values are still untouched.
 *
 * @param p_test  Name of the test.
 * @param p_line  The line, ends with a zero character. The parser gets it
 *                without the zero character.
 */
static void test_not_valid_line(const char *p_test, const char *p_line);

/**
 * @brief Makes a line that holds the untouched values
 *
 * @return A line with LINE_UNTOUCHED_CHARACTER at every place and the
 *         length LINE_UNTOUCHED_LENGTH.
 */
static line_t test_untouched_line();

/**
 * @brief Says whether a line still holds the untouched values
 *
 * @param line  The line after the calls of the line collector.
 *
 * @return true: the length and every character are untouched.
 */
static bool test_is_untouched(const line_t &line);

/**
 * @brief Gives the line collector bytes one by one
 *
 * @param[in]  p_bytes          First byte. A zero character is a byte like
 *                              any other.
 * @param[in]  byte_count       Bytes to give, 1 or more.
 * @param[out] line             The line of the line collector.
 * @param[out] early_end_count  Bytes before the last one that the line
 *                              collector did not answer with NO_LINE.
 *
 * @return The answer of the line collector to the last byte.
 */
static line_status_t test_add_bytes(const char *p_bytes,
                                    std::size_t byte_count, line_t &line,
                                    uint32_t &early_end_count);

/**
 * @brief Gives the line collector bytes that end with a good line: 4 checks
 *
 * The line holds the untouched values before the first byte. One check
 * that no byte before the last one ends a line, one for the answer LINE to
 * the last byte, one for the length and one for the characters.
 *
 * @param p_test      Name of the test.
 * @param p_name      The bytes in words, for the text of a failed check.
 * @param p_bytes     The bytes, the last one is LF. Ends with a zero
 *                    character, which is not given.
 * @param p_expected  The line that must come out. Ends with a zero
 *                    character, which is no part of the line.
 */
static void test_complete_line(const char *p_test, const char *p_name,
                               const char *p_bytes, const char *p_expected);

/**
 * @brief Gives the line collector bytes that give no line: 3 checks
 *
 * The line holds the untouched values before the first byte. One check
 * that no byte before the last one ends a line, one for the answer to the
 * last byte and one that the line is still untouched.
 *
 * @param p_test           Name of the test.
 * @param p_name           The bytes in words, for the text of a failed
 *                         check.
 * @param p_bytes          The bytes. Ends with a zero character, which is
 *                         not given.
 * @param expected_status  The answer to the last byte: ERR_TOO_LONG, or
 *                         NO_LINE when the bytes hold no LF.
 */
static void test_no_line(const char *p_test, const char *p_name,
                         const char *p_bytes, line_status_t expected_status);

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
 * @brief T1: range of the length
 *
 * Does: gives gravity_calc_init the lengths 0, -0.56, "not a number", the
 * limit 4 m, 4.001 m and then 0.56 m.
 * Expects: ERR_LENGTH, ERR_LENGTH, ERR_LENGTH, OK, ERR_LENGTH, OK.
 * Why: the length is typed by the user (F3). A length of 0 or below gives
 * a g of 0 or below. The limit itself must still be accepted.
 * Finds: the lower limit with >= instead of >; no upper limit, or the
 * limit itself rejected; a check that lets "not a number" through.
 */
static void test_length_range();

/**
 * @brief T2: the first period gives no g, the second one gives g
 *
 * Does: L = 0.56 m is set in T1. Gives the period 1503274 us twice.
 * Expects: first NO_VALUE_YET with T = 1.503274 s and g = 0. Then OK with
 * T = 1.503274 s and g = 9.783 m/s2, the example of the specification.
 * Why: PC02, the formula g = 4 pi^2 L / T^2. One period is not enough for
 * the mean of two.
 * Finds: g after one period; a wrong factor between us and s; T not
 * squared; the factor 4 pi^2 or L missing.
 */
static void test_first_and_second_period();

/**
 * @brief T3: a timeout deletes the stored periods
 *
 * Does: after T2 two periods are stored. Deletes them as for a message T,
 * then gives 1400000 us and 1600000 us.
 * Expects: NO_VALUE_YET with T = 1.4 s, then OK with T = 1.5 s and
 * g = 9.826 m/s2.
 * Why: PC03, periods before a timeout are not used. Two different periods
 * show that T is the mean of both.
 * Finds: a clear that leaves the count (g = 10.491 at the first period);
 * T from the newest or the older period only.
 */
static void test_timeout_deletes();

/**
 * @brief T4: only the last two periods are used
 *
 * Does: after T3 the periods 1.4 s and 1.6 s are stored. Gives 1600000 us
 * once more.
 * Expects: OK with T = 1.6 s, the mean of 1.6 s and 1.6 s.
 * Why: the third period must push the oldest one out.
 * Finds: the older period not replaced (T = 1.5 s); a mean of all periods
 * since the start (T = 1.533 s).
 */
static void test_last_two_periods();

/**
 * @brief T5: a period of 0 is not used
 *
 * Does: after T4 the periods 1.6 s and 1.6 s are stored. Gives the period
 * 0 with a result that holds -1, then gives 1400000 us.
 * Expects: ERR_PERIOD and the result still -1. Then OK with T = 1.5 s, the
 * mean of 1.6 s and 1.4 s.
 * Why: A9, T = 0 would be a division by zero. The period after it shows
 * that the 0 was not stored and deleted nothing.
 * Finds: no check for 0 (g is infinite); a 0 that is stored (T = 0.7 s) or
 * that deletes the periods (NO_VALUE_YET).
 */
static void test_period_zero();

/**
 * @brief T6: a new length, g = pi^2
 *
 * Does: sets L = 1 m, then gives the period 2000000 us twice.
 * Expects: OK from the init. NO_VALUE_YET for the first period, although
 * T5 left two periods. Then OK with g = pi^2, which prints as 9.870.
 * Why: for L = 1 m and T = 2 s the formula is g = pi^2, a value known to
 * all digits, so the small tolerance tests pi itself. A new length must
 * not be mixed with periods of the old one.
 * Finds: an init that keeps the old length or the old periods; a value of
 * pi that is right only in its first digits.
 */
static void test_new_length();

/**
 * @brief T7: the largest period
 *
 * Does: gives the largest uint32_t value, 4294967295 us, twice.
 * Expects: OK both times, T = 4294.967295 s.
 * Why: I3, the boundary of the type. The sum of two such periods does not
 * fit into uint32_t.
 * Finds: a mean that is made in uint32_t and wraps (T = 2147.48 s).
 */
static void test_largest_period();

/**
 * @brief T8: the message P
 *
 * Does: gives the parser the lines P1503274, P0000000 and P9999999.
 * Expects: PERIOD each time, with the periods 1503274, 0 and 9999999 us.
 * Address, value and error code are 0.
 * Why: PC02, the period comes from the message P. 1503274 has seven
 * different digits, so every place is tested. 0000000 and 9999999 are the
 * boundaries of 7 digits (I3). A period of 0 is a valid message, the
 * gravity calculation rejects it (T5).
 * Finds: digits that are put together in a wrong way; the digits read as
 * hexadecimal; a lower or an upper limit in the parser.
 */
static void test_message_period();

/**
 * @brief T9: the message T
 *
 * Does: gives the parser the line T.
 * Expects: TIMEOUT, all four values 0.
 * Why: PC03, the program must see a timeout to delete the periods. T has
 * no value, so the values show that a valid line writes all four.
 * Finds: T not known; values of a message without digits not written
 * (they stay 4294967295 and 255).
 */
static void test_message_timeout();

/**
 * @brief T10: the replies R and W
 *
 * Does: gives the parser the lines R0047, W010C and R09AF.
 * Expects: REPLY_READ with address 0x00 and value 0x47. REPLY_WRITE with
 * address 0x01 and value 0x0C. REPLY_READ with address 0x09 and value
 * 0xAF.
 * Why: U06, the replies are recognised. R0047 is the reply to a read of ID
 * and W010C the reply to a write of CTRL. 0, 9, A and F are the first and
 * the last digit of each group (I3).
 * Finds: R and W swapped; address and value swapped; digits that are put
 * together in a wrong way; A to F with a wrong value.
 */
static void test_message_reply();

/**
 * @brief T11: the reply E
 *
 * Does: gives the parser the lines E1, E2, E3, E4 and E6.
 * Expects: REPLY_ERROR each time with the error code 1, 2, 3, 4 and 6.
 * Why: U06. These are the five codes of gcsg_pkg.vhd.
 * Finds: a code that is missing in the list of the parser; the code not
 * written.
 */
static void test_message_error();

/**
 * @brief T12: the four wrong lines of the replay file
 *
 * Does: gives the parser the lines P15O3274 (the letter O), P150327 (6
 * digits), E5 and X.
 * Expects: NOT_VALID each time, the values not written.
 * Why: the specification asks for these lines (table Board Tests, row PC
 * program). The code 5 is not used by the FPGA.
 * Finds: a letter taken as a digit; a period that is too short; the code
 * 5 accepted; an unknown letter accepted.
 */
static void test_wrong_lines_of_replay();

/**
 * @brief T13: a wrong number of characters
 *
 * Does: gives the parser the lines P15032741, T0, R004, R00477, E and
 * E12.
 * Expects: NOT_VALID each time, the values not written.
 * Why: F3, each message has one length. Too short is tested for R and E
 * here and for P in T12, too long for every letter.
 * Finds: a length check that is missing or that allows more or fewer
 * digits; a T with characters behind it accepted.
 */
static void test_wrong_length();

/**
 * @brief T14: wrong characters
 *
 * Does: gives the parser the lines P150327A, R00:7, W010c, R00@7, E0, E7
 * and p1503274.
 * Expects: NOT_VALID each time, the values not written.
 * Why: I3. In ASCII the character : comes right after 9 and the character
 * @ right before A. The codes 0 and 7 stand next to the codes 1 and 6. The
 * FPGA sends upper case only.
 * Finds: a hexadecimal digit accepted in a period; a comparison that is
 * off by one character; lower case accepted; the codes 0 or 7 accepted.
 */
static void test_wrong_characters();

/**
 * @brief T15: the length that is given to the parser, and no line
 *
 * Does: gives the parser T123 with the length 1, P1503274 with the length
 * 7, T with the length 0 and no line at all (a null pointer).
 * Expects: TIMEOUT, then NOT_VALID three times.
 * Why: B7, the parser may read only as many characters as the caller
 * says. The buffer of a line has no zero character at its end, and an
 * empty line can stand in a buffer that still holds an old message.
 * Finds: a parser that looks for the zero character instead of using the
 * length; the letter read from an empty line; a null pointer that is
 * read (the test program then stops with a crash).
 */
static void test_line_length();

/**
 * @brief T16: a message becomes a line
 *
 * Does: gives the line collector P1503274 CR LF and then T CR LF, byte by
 * byte.
 * Expects: NO_LINE up to the LF. At the LF the answer LINE, with the line
 * P1503274 (8 characters) and then the line T (1 character).
 * Why: this is what the FPGA sends (tx_seq_a.vhd). P and 7 digits is the
 * longest message, T the shortest (I3). The second line shows that a new
 * line starts empty.
 * Finds: the CR or the LF left in the line; a buffer that is too small for
 * the longest message and its CR; a line that ends at the CR; characters
 * of the line before still stored.
 */
static void test_line_message();

/**
 * @brief T17: where a line ends and which CR is removed
 *
 * Does: gives R0047 LF (no CR), CR LF, LF alone and T CR CR LF.
 * Expects: LINE each time. The lines are R0047, an empty line, an empty
 * line and T CR (2 characters).
 * Why: the LF ends a line, the CR does not. Only one CR is removed, the
 * one right in front of the LF. So a line with a CR too many reaches the
 * parser with that CR and is not valid. An empty line is a line, the
 * program counts it as ignored.
 * Finds: the last character removed without a look at it; a line without
 * a CR not reported; an empty line not reported; the place before the
 * buffer read when no character is stored (LF alone, seen only with the
 * sanitizers of the compiler); every CR removed, so that T CR CR becomes
 * the valid message T.
 */
static void test_line_end();

/**
 * @brief T18: a line that is longer than a message
 *
 * Does: gives P15032741 LF (9 characters, no CR), then P1503274 CR X LF
 * (10 characters), then T CR LF.
 * Expects: ERR_TOO_LONG at the LF of the first two and nowhere before, the
 * line not written. Then LINE with the line T.
 * Why: B3, the buffer has a fixed size of 9 characters. Nine characters
 * without a CR fit into it, so the length is checked at the LF too. In the
 * second line the buffer ends with P1503274 CR and the X does not fit: a
 * collector that forgets this gives the valid period P1503274. A long line
 * is counted once, and the line after it must be read again.
 * Finds: a line of 9 characters cut to 8 or copied into a line of 8; a
 * character that does not fit dropped without a mark; a long line reported
 * before its LF; a collector that stays in "too long" for ever.
 */
static void test_line_too_long();

/**
 * @brief T19: a zero byte is a byte like any other
 *
 * Does: gives the bytes R, 0, a zero byte, 4, 7, CR, LF.
 * Expects: LINE with 5 characters, the third one is the zero byte.
 * Why: at a wrong baud rate any byte can come. In C a zero byte ends a
 * text, and the line must not be cut there.
 * Finds: a collector that leaves the zero byte out or ends the line with
 * it.
 */
static void test_line_zero_byte();

/**
 * @brief T20: the init starts with an empty line
 *
 * Does: gives 10 characters X without an LF, calls line_reader_init and
 * then gives T CR LF.
 * Expects: LINE with the line T.
 * Why: the program calls the init before the first byte. After the 10
 * characters the buffer is full and the line is marked as too long, so the
 * init must clear both.
 * Finds: an init that keeps the stored characters or the mark "too long"
 * (the answer is ERR_TOO_LONG both times).
 */
static void test_line_init();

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
/*
 * F1: the return value of every print is dropped with (void). The result
 * of the tests is also in the return value of the program.
 */

int main()
{
    int exit_code = EXIT_FAILURE;

    test_length_range();
    test_first_and_second_period();
    test_timeout_deletes();
    test_last_two_periods();
    test_period_zero();
    test_new_length();
    test_largest_period();
    test_message_period();
    test_message_timeout();
    test_message_reply();
    test_message_error();
    test_wrong_lines_of_replay();
    test_wrong_length();
    test_wrong_characters();
    test_line_length();
    test_line_message();
    test_line_end();
    test_line_too_long();
    test_line_zero_byte();
    test_line_init();
    test_port_no_input();
    test_port_not_a_port();
    test_port_wrong_baud();
    test_port_setup();
    test_port_baud_reset();

    if (s_fail_count == 0u)
    {
        (void)std::printf("Everything is fine: %" PRIu32 " checks passed\n",
                          s_pass_count);
        exit_code = EXIT_SUCCESS;
    }
    else
    {
        (void)std::printf("%" PRIu32 " of %" PRIu32 " checks failed\n",
                          s_fail_count, s_pass_count + s_fail_count);
    }

    return exit_code;
}

static void test_check(bool is_ok, const char *p_message)
{
    if (is_ok)
    {
        ++s_pass_count;
    }
    else
    {
        ++s_fail_count;
        (void)std::printf("FAILED: %s\n", p_message);
    }
}

static void test_check_near(double value, double expected, double tolerance,
                            const char *p_message)
{
    /* "not a number" fails: a comparison with it is always false */
    test_check(std::fabs(value - expected) <= tolerance, p_message);
}

static void test_check_line(bool is_ok, const char *p_test,
                            const char *p_line, const char *p_thing)
{
    std::array<char, CHECK_TEXT_SIZE> text = {};

    /* B3: snprintf never writes more than the size, a long text is cut */
    (void)std::snprintf(text.data(), text.size(), "%s: line \"%s\": %s",
                        p_test, p_line, p_thing);

    test_check(is_ok, text.data());
}

static void test_valid_line(const char *p_test, const char *p_line,
                            message_type_t expected_type,
                            const message_values_t &expected)
{
    message_values_t values = VALUES_UNTOUCHED;

    const message_type_t type =
        message_parser_parse(p_line, std::strlen(p_line), values);

    test_check_line(type == expected_type, p_test, p_line, "type");
    test_check_line(values.period_us == expected.period_us, p_test, p_line,
                    "period");
    test_check_line(values.reg_addr == expected.reg_addr, p_test, p_line,
                    "address");
    test_check_line(values.reg_value == expected.reg_value, p_test, p_line,
                    "value");
    test_check_line(values.error_code == expected.error_code, p_test, p_line,
                    "error code");
}

static void test_not_valid_line(const char *p_test, const char *p_line)
{
    message_values_t values = VALUES_UNTOUCHED;

    const message_type_t type =
        message_parser_parse(p_line, std::strlen(p_line), values);

    const bool is_untouched =
        (values.period_us == VALUES_UNTOUCHED.period_us) &&
        (values.reg_addr == VALUES_UNTOUCHED.reg_addr) &&
        (values.reg_value == VALUES_UNTOUCHED.reg_value) &&
        (values.error_code == VALUES_UNTOUCHED.error_code);

    test_check_line(type == message_type_t::NOT_VALID, p_test, p_line,
                    "type");
    test_check_line(is_untouched, p_test, p_line, "values not written");
}

static line_t test_untouched_line()
{
    line_t line = {{}, LINE_UNTOUCHED_LENGTH};

    line.text.fill(LINE_UNTOUCHED_CHARACTER);

    return line;
}

static bool test_is_untouched(const line_t &line)
{
    bool is_untouched = (line.length == LINE_UNTOUCHED_LENGTH);

    for (std::size_t index = 0u; index < line.text.size(); ++index)
    {
        if (line.text[index] != LINE_UNTOUCHED_CHARACTER)
        {
            is_untouched = false;
        }
    }

    return is_untouched;
}

static line_status_t test_add_bytes(const char *p_bytes,
                                    std::size_t byte_count, line_t &line,
                                    uint32_t &early_end_count)
{
    line_status_t status = line_status_t::NO_LINE;

    early_end_count = 0u;

    for (std::size_t index = 0u; index < byte_count; ++index)
    {
        /* The answer so far belongs to a byte before the last one */
        if (status != line_status_t::NO_LINE)
        {
            ++early_end_count;
        }

        status = line_reader_add_byte(p_bytes[index], line);
    }

    return status;
}

static void test_complete_line(const char *p_test, const char *p_name,
                               const char *p_bytes, const char *p_expected)
{
    line_t line = test_untouched_line();
    uint32_t early_end_count = 0u;
    const std::size_t expected_length = std::strlen(p_expected);

    const line_status_t status = test_add_bytes(
        p_bytes, std::strlen(p_bytes), line, early_end_count);

    /* B7: the text is compared only when the expected line fits into it */
    const bool is_text_equal =
        (expected_length <= line.text.size()) &&
        (std::memcmp(line.text.data(), p_expected, expected_length) == 0);

    test_check_line(early_end_count == 0u, p_test, p_name,
                    "no early line end");
    test_check_line(status == line_status_t::LINE, p_test, p_name, "status");
    test_check_line(line.length == expected_length, p_test, p_name,
                    "length");
    test_check_line(is_text_equal, p_test, p_name, "text");
}

static void test_no_line(const char *p_test, const char *p_name,
                         const char *p_bytes, line_status_t expected_status)
{
    line_t line = test_untouched_line();
    uint32_t early_end_count = 0u;

    const line_status_t status = test_add_bytes(
        p_bytes, std::strlen(p_bytes), line, early_end_count);

    test_check_line(early_end_count == 0u, p_test, p_name,
                    "no early line end");
    test_check_line(status == expected_status, p_test, p_name, "status");
    test_check_line(test_is_untouched(line), p_test, p_name,
                    "line not written");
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

static void test_length_range()
{
    test_check(gravity_calc_init(0.0) == gravity_status_t::ERR_LENGTH,
               "T1: length 0");
    test_check(gravity_calc_init(-LENGTH_EXAMPLE_M) ==
                   gravity_status_t::ERR_LENGTH,
               "T1: negative length");
    test_check(gravity_calc_init(std::nan("")) ==
                   gravity_status_t::ERR_LENGTH,
               "T1: length that is not a number");
    test_check(gravity_calc_init(GRAVITY_LENGTH_MAX_M) ==
                   gravity_status_t::OK,
               "T1: length at the limit");
    test_check(gravity_calc_init(GRAVITY_LENGTH_MAX_M + 0.001) ==
                   gravity_status_t::ERR_LENGTH,
               "T1: length above the limit");
    test_check(gravity_calc_init(LENGTH_EXAMPLE_M) == gravity_status_t::OK,
               "T1: length 0.56 m");
}

static void test_first_and_second_period()
{
    gravity_result_t result = {UNTOUCHED, UNTOUCHED};

    test_check(gravity_calc_add_period(1503274u, result) ==
                   gravity_status_t::NO_VALUE_YET,
               "T2: first period: status");
    test_check_near(result.period_s, 1.503274, PERIOD_TOLERANCE_S,
                    "T2: first period: T");
    test_check_near(result.gravity_m_s2, 0.0, 0.0, "T2: first period: g");

    test_check(gravity_calc_add_period(1503274u, result) ==
                   gravity_status_t::OK,
               "T2: second period: status");
    test_check_near(result.period_s, 1.503274, PERIOD_TOLERANCE_S,
                    "T2: second period: T");
    test_check_near(result.gravity_m_s2, 9.783, GRAVITY_PRINT_TOLERANCE_M_S2,
                    "T2: second period: g");
}

static void test_timeout_deletes()
{
    gravity_result_t result = {UNTOUCHED, UNTOUCHED};

    gravity_calc_clear_periods();

    test_check(gravity_calc_add_period(1400000u, result) ==
                   gravity_status_t::NO_VALUE_YET,
               "T3: first period after the timeout: status");
    test_check_near(result.period_s, 1.4, PERIOD_TOLERANCE_S,
                    "T3: first period after the timeout: T");

    test_check(gravity_calc_add_period(1600000u, result) ==
                   gravity_status_t::OK,
               "T3: second period after the timeout: status");
    test_check_near(result.period_s, 1.5, PERIOD_TOLERANCE_S,
                    "T3: second period after the timeout: T");
    test_check_near(result.gravity_m_s2, 9.826, GRAVITY_PRINT_TOLERANCE_M_S2,
                    "T3: second period after the timeout: g");
}

static void test_last_two_periods()
{
    gravity_result_t result = {UNTOUCHED, UNTOUCHED};

    test_check(gravity_calc_add_period(1600000u, result) ==
                   gravity_status_t::OK,
               "T4: third period: status");
    test_check_near(result.period_s, 1.6, PERIOD_TOLERANCE_S,
                    "T4: third period: T");
}

static void test_period_zero()
{
    gravity_result_t result = {UNTOUCHED, UNTOUCHED};

    test_check(gravity_calc_add_period(0u, result) ==
                   gravity_status_t::ERR_PERIOD,
               "T5: period 0: status");
    test_check_near(result.period_s, UNTOUCHED, 0.0,
                    "T5: period 0: T not written");
    test_check_near(result.gravity_m_s2, UNTOUCHED, 0.0,
                    "T5: period 0: g not written");

    test_check(gravity_calc_add_period(1400000u, result) ==
                   gravity_status_t::OK,
               "T5: period after the 0: status");
    test_check_near(result.period_s, 1.5, PERIOD_TOLERANCE_S,
                    "T5: period after the 0: T");
}

static void test_new_length()
{
    gravity_result_t result = {UNTOUCHED, UNTOUCHED};

    test_check(gravity_calc_init(1.0) == gravity_status_t::OK,
               "T6: length 1 m");

    test_check(gravity_calc_add_period(2000000u, result) ==
                   gravity_status_t::NO_VALUE_YET,
               "T6: first period: status");

    test_check(gravity_calc_add_period(2000000u, result) ==
                   gravity_status_t::OK,
               "T6: second period: status");
    test_check_near(result.gravity_m_s2, PI_SQUARED,
                    GRAVITY_EXACT_TOLERANCE_M_S2, "T6: g is pi^2");
    test_check_near(result.gravity_m_s2, 9.870, GRAVITY_PRINT_TOLERANCE_M_S2,
                    "T6: g prints as 9.870");
}

static void test_largest_period()
{
    gravity_result_t result = {UNTOUCHED, UNTOUCHED};

    test_check(gravity_calc_add_period(UINT32_MAX, result) ==
                   gravity_status_t::OK,
               "T7: first largest period: status");
    test_check(gravity_calc_add_period(UINT32_MAX, result) ==
                   gravity_status_t::OK,
               "T7: second largest period: status");
    test_check_near(result.period_s, 4294.967295, PERIOD_TOLERANCE_S,
                    "T7: T");
}

static void test_message_period()
{
    test_valid_line("T8", "P1503274", message_type_t::PERIOD,
                    {1503274u, 0u, 0u, 0u});
    test_valid_line("T8", "P0000000", message_type_t::PERIOD,
                    {0u, 0u, 0u, 0u});
    test_valid_line("T8", "P9999999", message_type_t::PERIOD,
                    {9999999u, 0u, 0u, 0u});
}

static void test_message_timeout()
{
    test_valid_line("T9", "T", message_type_t::TIMEOUT, {0u, 0u, 0u, 0u});
}

static void test_message_reply()
{
    test_valid_line("T10", "R0047", message_type_t::REPLY_READ,
                    {0u, 0x00u, 0x47u, 0u});
    test_valid_line("T10", "W010C", message_type_t::REPLY_WRITE,
                    {0u, 0x01u, 0x0Cu, 0u});
    test_valid_line("T10", "R09AF", message_type_t::REPLY_READ,
                    {0u, 0x09u, 0xAFu, 0u});
}

static void test_message_error()
{
    test_valid_line("T11", "E1", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 1u});
    test_valid_line("T11", "E2", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 2u});
    test_valid_line("T11", "E3", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 3u});
    test_valid_line("T11", "E4", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 4u});
    test_valid_line("T11", "E6", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 6u});
}

static void test_wrong_lines_of_replay()
{
    test_not_valid_line("T12", "P15O3274");
    test_not_valid_line("T12", "P150327");
    test_not_valid_line("T12", "E5");
    test_not_valid_line("T12", "X");
}

static void test_wrong_length()
{
    test_not_valid_line("T13", "P15032741");
    test_not_valid_line("T13", "T0");
    test_not_valid_line("T13", "R004");
    test_not_valid_line("T13", "R00477");
    test_not_valid_line("T13", "E");
    test_not_valid_line("T13", "E12");
}

static void test_wrong_characters()
{
    test_not_valid_line("T14", "P150327A");
    test_not_valid_line("T14", "R00:7");
    test_not_valid_line("T14", "W010c");
    test_not_valid_line("T14", "R00@7");
    test_not_valid_line("T14", "E0");
    test_not_valid_line("T14", "E7");
    test_not_valid_line("T14", "p1503274");
}

static void test_line_length()
{
    message_values_t values = VALUES_UNTOUCHED;

    /* Only the first character belongs to the line: it is the message T */
    test_check(message_parser_parse("T123", 1u, values) ==
                   message_type_t::TIMEOUT,
               "T15: T123 with the length 1: type");

    /* The last digit does not belong to the line: it is P150327 */
    test_check(message_parser_parse("P1503274", 7u, values) ==
                   message_type_t::NOT_VALID,
               "T15: P1503274 with the length 7: type");

    /* An empty line, the T is an old character in the buffer */
    test_check(message_parser_parse("T", 0u, values) ==
                   message_type_t::NOT_VALID,
               "T15: T with the length 0: type");

    test_check(message_parser_parse(nullptr, 1u, values) ==
                   message_type_t::NOT_VALID,
               "T15: no line: type");
}

static void test_line_message()
{
    test_complete_line("T16", "P1503274 CR LF", "P1503274\r\n", "P1503274");
    test_complete_line("T16", "T CR LF", "T\r\n", "T");
}

static void test_line_end()
{
    test_complete_line("T17", "R0047 LF", "R0047\n", "R0047");
    test_complete_line("T17", "CR LF", "\r\n", "");
    test_complete_line("T17", "LF", "\n", "");
    test_complete_line("T17", "T CR CR LF", "T\r\r\n", "T\r");
}

static void test_line_too_long()
{
    test_no_line("T18", "P15032741 LF", "P15032741\n",
                 line_status_t::ERR_TOO_LONG);
    test_no_line("T18", "P1503274 CR X LF", "P1503274\rX\n",
                 line_status_t::ERR_TOO_LONG);
    test_complete_line("T18", "T CR LF after a long line", "T\r\n", "T");
}

static void test_line_zero_byte()
{
    /* An array, a text in quotes would end at the zero byte */
    const std::array<char, 7> bytes = {'R', '0', '\0', '4', '7', '\r', '\n'};
    const std::array<char, 5> expected = {'R', '0', '\0', '4', '7'};
    line_t line = test_untouched_line();
    uint32_t early_end_count = 0u;

    const line_status_t status =
        test_add_bytes(bytes.data(), bytes.size(), line, early_end_count);

    test_check(early_end_count == 0u, "T19: zero byte: no early line end");
    test_check(status == line_status_t::LINE, "T19: zero byte: status");
    test_check(line.length == expected.size(), "T19: zero byte: length");
    test_check(std::memcmp(line.text.data(), expected.data(),
                           expected.size()) == 0,
               "T19: zero byte: text");
}

static void test_line_init()
{
    /* Ten characters and no LF: a full buffer and the mark "too long" */
    const char *const p_long_bytes = "XXXXXXXXXX";
    line_t line = test_untouched_line();
    uint32_t early_end_count = 0u;

    (void)test_add_bytes(p_long_bytes, std::strlen(p_long_bytes), line,
                         early_end_count);
    line_reader_init();
    test_complete_line("T20", "T CR LF after the init", "T\r\n", "T");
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
