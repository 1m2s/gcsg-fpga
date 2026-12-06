/**
 * @file gravity_calc.cpp
 * @brief Implementation of the gravity calculation
 *
 * The length and the two newest periods are file-static variables. The
 * periods stay in microseconds as the FPGA sends them. They become seconds
 * in one place only, after the mean is made. The public functions are
 * documented in gravity_calc.h.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include "gravity_calc.h"

/******************************************************************************
 Constants
******************************************************************************/
/* pi with 21 digits, C++17 has no constant for it in its library */
static constexpr double PI = 3.14159265358979323846;

/* The factor 4 pi^2 of g = 4 pi^2 L / T^2 */
static constexpr double FOUR_PI_SQUARED = 4.0 * PI * PI;

/* Microseconds in one second */
static constexpr double US_PER_S = 1.0e6;

/* Periods that make the mean T, as in the specification (PC Software) */
static constexpr uint32_t PERIODS_FOR_MEAN = 2u;

/******************************************************************************
 Private Data
******************************************************************************/
/*
 * All four are written by gravity_calc_init, the three period variables
 * also by gravity_calc_clear_periods and gravity_calc_add_period. The
 * program has one thread, so nothing protects them.
 */

/* Pendulum length in m, 0.0 until gravity_calc_init has stored one */
static double s_length_m = 0.0;

/* The period before the newest one, us */
static uint32_t s_period_older_us = 0u;

/* The newest period, us */
static uint32_t s_period_newer_us = 0u;

/* Periods that are stored: 0, 1 or 2 */
static uint32_t s_period_count = 0u;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief Mean of the stored periods in seconds
 *
 * With one stored period the mean is that period. With two it is half of
 * their sum.
 *
 * @return Mean period, s. Only valid when at least one period is stored.
 */
static double gravity_calc_mean_period_s();

/******************************************************************************
 Function Definitions
******************************************************************************/
gravity_status_t gravity_calc_init(double length_m)
{
    gravity_status_t status = gravity_status_t::ERR_LENGTH;

    /* F3: "not a number" fails both comparisons, so it is rejected too */
    if ((length_m > 0.0) && (length_m <= GRAVITY_LENGTH_MAX_M))
    {
        s_length_m = length_m;
        gravity_calc_clear_periods();
        status = gravity_status_t::OK;
    }

    return status;
}

void gravity_calc_clear_periods()
{
    s_period_older_us = 0u;
    s_period_newer_us = 0u;
    s_period_count = 0u;
}

gravity_status_t gravity_calc_add_period(uint32_t period_us,
                                         gravity_result_t &result)
{
    gravity_status_t status = gravity_status_t::ERR_PERIOD;

    /* A9: T is the divisor of g = 4 pi^2 L / T^2, so T = 0 gives no value */
    if (period_us != 0u)
    {
        /* The older period is dropped, the newest one takes its place */
        s_period_older_us = s_period_newer_us;
        s_period_newer_us = period_us;

        /* The count stops at 2, more periods than that are not stored */
        if (s_period_count < PERIODS_FOR_MEAN)
        {
            ++s_period_count;
        }

        result.period_s = gravity_calc_mean_period_s();

        if (s_period_count == PERIODS_FOR_MEAN)
        {
            result.gravity_m_s2 = (FOUR_PI_SQUARED * s_length_m) /
                                  (result.period_s * result.period_s);
            status = gravity_status_t::OK;
        }
        else
        {
            result.gravity_m_s2 = 0.0;
            status = gravity_status_t::NO_VALUE_YET;
        }
    }

    return status;
}

static double gravity_calc_mean_period_s()
{
    double period_mean_us = static_cast<double>(s_period_newer_us);

    if (s_period_count == PERIODS_FOR_MEAN)
    {
        /* A2: the sum is made in double, a sum in uint32_t could wrap */
        period_mean_us = (static_cast<double>(s_period_older_us) +
                          static_cast<double>(s_period_newer_us)) /
                         static_cast<double>(PERIODS_FOR_MEAN);
    }

    /* H6: the only place where microseconds become seconds */
    return period_mean_us / US_PER_S;
}
