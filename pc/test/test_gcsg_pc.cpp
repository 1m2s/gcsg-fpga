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
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include <array>
#include <cinttypes>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "gravity_calc.h"
#include "message_parser.h"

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

/* Characters of the text of one parser check, with the zero character */
static constexpr std::size_t CHECK_TEXT_SIZE = 64u;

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
 * @brief One check of the parser, its text is put together from three parts
 *
 * The text of a failed check is: test: line "line": thing.
 *
 * @param is_ok    true when the checked thing is as expected.
 * @param p_test   Name of the test, for example T8.
 * @param p_line   The line that was given to the parser.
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
