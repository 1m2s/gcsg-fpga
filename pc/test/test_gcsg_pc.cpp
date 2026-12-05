/**
 * @file test_gcsg_pc.cpp
 * @brief Self-checking test program of the PC program
 *
 * Every check counts as passed or failed, as in the VHDL testbenches. The
 * last line is "Everything is fine: N checks passed" or the number of
 * failed checks. The program returns an error when a check failed.
 *
 * The tests run in the order T1 to T7 on the one state of gravity_calc.
 * T2 to T5 are one measurement: each of them goes on where the test before
 * it stopped. T6 starts again with a new length, T7 goes on after T6.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include <cinttypes>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>

#include "gravity_calc.h"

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
