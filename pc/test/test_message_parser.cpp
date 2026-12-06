/**
 * @file test_message_parser.cpp
 * @brief Self-checking test program of the message parser
 *
 * Every check counts as passed or failed, as in the VHDL testbenches. The
 * last line is "Everything is fine: N checks passed" or the number of
 * failed checks. The program returns an error when a check failed. The
 * counting and the last line are the job of test_check.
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
#include <cstdint>
#include <cstring>

#include "message_parser.h"
#include "test_check.h"

/******************************************************************************
 Constants
******************************************************************************/
/*
 * Values that no line of the parser tests gives. A value that is still so
 * after a call was not written.
 */
static constexpr message_values_t VALUES_UNTOUCHED = {UINT32_MAX, UINT8_MAX,
                                                      UINT8_MAX, UINT8_MAX};

/******************************************************************************
 Private Function Declarations
******************************************************************************/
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
 * Does: gives the parser the lines E1, E2, E3, E4, E5 and E6.
 * Expects: REPLY_ERROR each time with the error code 1 to 6.
 * Why: U06. These are the six codes of gcsg_pkg.vhd. E5 is the reply to a
 * write with a value that is out of range (C04).
 * Finds: a code that is missing in the list of the parser; the code not
 * written.
 */
static void test_message_error();

/**
 * @brief T12: the four wrong lines of the replay file
 *
 * Does: gives the parser the lines P15O3274 (the letter O), P150327 (6
 * digits), E7 and X.
 * Expects: NOT_VALID each time, the values not written.
 * Why: the specification asks for these lines (table Board Tests, row PC
 * program). The last code of the FPGA is 6, so 7 is the first digit after
 * the codes (I3).
 * Finds: a letter taken as a digit; a period that is too short; the code
 * 7 accepted; an unknown letter accepted.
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
 * Does: gives the parser the lines P150327A, R00:7, W010c, R00@7, E0 and
 * p1503274.
 * Expects: NOT_VALID each time, the values not written.
 * Why: I3. In ASCII the character : comes right after 9 and the character
 * @ right before A. The code 0 stands right before the first code 1. The
 * code 7, right after the last code 6, is tested in T12. The FPGA sends
 * upper case only.
 * Finds: a hexadecimal digit accepted in a period; a comparison that is
 * off by one character; lower case accepted; the code 0 accepted.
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
int main()
{
    test_message_period();
    test_message_timeout();
    test_message_reply();
    test_message_error();
    test_wrong_lines_of_replay();
    test_wrong_length();
    test_wrong_characters();
    test_line_length();

    /* The last line and the return value come from the check counter */
    return test_check_report();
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
    test_valid_line("T11", "E5", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 5u});
    test_valid_line("T11", "E6", message_type_t::REPLY_ERROR,
                    {0u, 0u, 0u, 6u});
}

static void test_wrong_lines_of_replay()
{
    test_not_valid_line("T12", "P15O3274");
    test_not_valid_line("T12", "P150327");
    test_not_valid_line("T12", "E7");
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
