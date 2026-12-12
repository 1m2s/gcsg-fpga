/**
 * @file gravity_calc.h
 * @brief Gravity from the pendulum length and the measured periods
 *
 * The module keeps the pendulum length and the last two periods. Each new
 * period gives the mean T of the stored periods and, from the second period
 * on, g = 4 pi^2 L / T^2. A timeout deletes the stored periods. There is
 * one pendulum, so the module has one state. gravity_calc_init must be
 * called first.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#ifndef GRAVITY_CALC_H
#define GRAVITY_CALC_H

#include <cstdint>

/******************************************************************************
 Constants
******************************************************************************/
/**
 * Longest pendulum that is accepted, in metres. A pendulum of 3.98 m has a
 * period of 4 s. That is the timeout limit of the FPGA (timeout_bcd_c in
 * gcsg_pkg.vhd), so a longer pendulum gives only timeouts. The limit also
 * stops a length that was typed in cm or mm.
 */
constexpr double GRAVITY_LENGTH_MAX_M = 4.0;

/******************************************************************************
 Types
******************************************************************************/
/** @brief What a function of this module answers */
enum class gravity_status_t
{
    OK = 0,        /**< done; after a period: g is calculated */
    NO_VALUE_YET,  /**< the period is stored, it is the first one: no g */
    ERR_PERIOD,    /**< period 0: not stored, nothing changed */
    ERR_LENGTH     /**< length not above 0 or above the limit: not stored */
};

/** @brief The values of one output line */
struct gravity_result_t
{
    double period_s;      /**< mean of the stored periods, s */
    double gravity_m_s2;  /**< g, m/s2; 0.0 when there is no value yet */
};

/******************************************************************************
 Function Declarations
******************************************************************************/
/**
 * @brief Set the pendulum length and delete the stored periods
 *
 * Given a length in the allowed range, the module stores it and starts
 * without a period. A length outside the range changes nothing.
 *
 * @param[in] length_m  Pendulum length from the pivot to the centre of mass
 *                      of the bob, m, above 0 up to GRAVITY_LENGTH_MAX_M.
 *
 * @return OK: the length is stored. ERR_LENGTH: the length is 0, negative,
 *         above the limit or not a number.
 *
 * @note Call it once before the other functions. One thread only.
 */
gravity_status_t gravity_calc_init(double length_m);

/**
 * @brief Delete the stored periods, the length stays
 *
 * Called when the FPGA reports a timeout: the pendulum has stopped or the
 * beam was missed, so the old periods must not be mixed with new ones.
 * The next period is then again a first period.
 *
 * @note One thread only.
 */
void gravity_calc_clear_periods();

/**
 * @brief Store a new period and calculate g when two periods are stored
 *
 * Given a period above 0, the module drops its older period and stores the
 * new one. With one stored period the result holds that period and no g.
 * With two stored periods the result holds their mean and g.
 *
 * @param[in]  period_us  Period from the message P, us, above 0.
 * @param[out] result     Period in s and g in m/s2. Written when the return
 *                        value is OK or NO_VALUE_YET, not written on
 *                        ERR_PERIOD.
 *
 * @return OK: result holds the mean period and g. NO_VALUE_YET: first
 *         period, result holds this period and g = 0.0. ERR_PERIOD: the
 *         period is 0, nothing is stored.
 *
 * @note gravity_calc_init must have returned OK before. One thread only.
 */
gravity_status_t gravity_calc_add_period(uint32_t period_us,
                                         gravity_result_t &result);

#endif /* GRAVITY_CALC_H */
