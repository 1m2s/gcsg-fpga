/**
 * @file test_check.h
 * @brief Counts the checks of one test program and prints its last line
 *
 * The PC program has one self-checking test program for each module:
 * test_gravity_calc (T1 to T7), test_message_parser (T8 to T15),
 * test_line_reader (T16 to T20) and test_serial_port (T21 to T25). Every
 * check counts as passed or failed, as in the VHDL testbenches, and a
 * failed check prints one line. The last line of a test program is
 * "Everything is fine: N checks passed" or the number of failed checks.
 * Each test program is linked with this module, so each one has counts of
 * its own.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#ifndef TEST_CHECK_H
#define TEST_CHECK_H

/******************************************************************************
 Function Declarations
******************************************************************************/
/**
 * @brief One check: counts it and prints the message when it failed
 *
 * @param[in] is_ok      true when the checked thing is as expected.
 * @param[in] p_message  Text that names the test and the checked thing.
 */
void test_check(bool is_ok, const char *p_message);

/**
 * @brief One check of a number with decimals
 *
 * Passes when value is not further than tolerance from expected. A value
 * that is "not a number" fails.
 *
 * @param[in] value      The number from the module.
 * @param[in] expected   The number it must be.
 * @param[in] tolerance  Allowed difference, 0.0 or above, same unit.
 * @param[in] p_message  Text that names the test and the checked thing.
 */
void test_check_near(double value, double expected, double tolerance,
                     const char *p_message);

/**
 * @brief One check on a line, its text is put together from three parts
 *
 * The text of a failed check is: test: line "line": thing.
 *
 * @param[in] is_ok    true when the checked thing is as expected.
 * @param[in] p_test   Name of the test, for example T8.
 * @param[in] p_line   The line that was given to the parser, or the name of
 *                     the bytes that were given to the line collector.
 * @param[in] p_thing  The checked thing, for example type.
 */
void test_check_line(bool is_ok, const char *p_test,
                     const char *p_line, const char *p_thing);

/**
 * @brief Print the last line of the test program
 *
 * Prints "Everything is fine: N checks passed" when no check failed. When
 * a check failed, it prints the number of failed checks and the number of
 * all checks.
 *
 * @return EXIT_SUCCESS: no check failed. EXIT_FAILURE: at least one check
 *         failed. main returns this value, so make stops at a failed
 *         check.
 *
 * @note The counts are one state of the test program. One thread only.
 */
int test_check_report();

#endif /* TEST_CHECK_H */
