/**
 * @file test_check.cpp
 * @brief Implementation of the check counter of the test programs
 *
 * Two counts, one for the passed and one for the failed checks. Every kind
 * of check ends in test_check, so each check is counted once. The public
 * functions are documented in test_check.h.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include "test_check.h"

#include <array>
#include <cinttypes>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>

/******************************************************************************
 Constants
******************************************************************************/
/* Characters of the text of one line check, with the zero character */
static constexpr std::size_t CHECK_TEXT_SIZE = 64u;

/******************************************************************************
 Private Data
******************************************************************************/
/*
 * Passed and failed checks. Written by test_check, read by
 * test_check_report.
 */
static uint32_t s_pass_count = 0u;
static uint32_t s_fail_count = 0u;

/******************************************************************************
 Function Definitions
******************************************************************************/
/*
 * F1: the return value of every print is dropped with (void). The result
 * of the tests is also in the return value of the program.
 */

void test_check(bool is_ok, const char *p_message)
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

void test_check_near(double value, double expected, double tolerance,
                     const char *p_message)
{
    /* "not a number" fails: a comparison with it is always false */
    test_check(std::fabs(value - expected) <= tolerance, p_message);
}

void test_check_line(bool is_ok, const char *p_test,
                     const char *p_line, const char *p_thing)
{
    std::array<char, CHECK_TEXT_SIZE> text = {};

    /* B3: snprintf never writes more than the size, a long text is cut */
    (void)std::snprintf(text.data(), text.size(), "%s: line \"%s\": %s",
                        p_test, p_line, p_thing);

    test_check(is_ok, text.data());
}

int test_check_report()
{
    int exit_code = EXIT_FAILURE;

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
