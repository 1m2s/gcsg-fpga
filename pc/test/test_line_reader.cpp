/**
 * @file test_line_reader.cpp
 * @brief Self-checking test program of the line collector
 *
 * Every check counts as passed or failed, as in the VHDL testbenches. The
 * last line is "Everything is fine: N checks passed" or the number of
 * failed checks. The program returns an error when a check failed. The
 * counting and the last line are the job of test_check.
 *
 * The tests T16 to T20 run in this order on the one state of line_reader.
 * Each of them ends with a whole line, so the next test starts with an
 * empty line.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

#include "line_reader.h"
#include "test_check.h"

/******************************************************************************
 Constants
******************************************************************************/
/*
 * A character that no line of the line collector tests holds and a length
 * that no line has. A line that still holds them after a call was not
 * written.
 */
static constexpr char LINE_UNTOUCHED_CHARACTER = '#';
static constexpr std::size_t LINE_UNTOUCHED_LENGTH = SIZE_MAX;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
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

/******************************************************************************
 Function Definitions
******************************************************************************/
int main()
{
    test_line_message();
    test_line_end();
    test_line_too_long();
    test_line_zero_byte();
    test_line_init();

    /* The last line and the return value come from the check counter */
    return test_check_report();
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
