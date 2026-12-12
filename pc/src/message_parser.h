/**
 * @file message_parser.h
 * @brief Recognises one message of the FPGA and reads its values
 *
 * The FPGA sends five messages, all in ASCII: P and 7 decimal digits (a
 * period in us), T alone (a timeout), R or W and 4 hexadecimal digits (the
 * reply to a read or a write: 2 digits of the address, 2 digits of the
 * value) and E and one digit (a rejected command). The module gets one line
 * without CR and LF and says which message it is. It is strict: only a line
 * that the FPGA can send is valid (tx_seq_a.vhd, gcsg_pkg.vhd). The module
 * keeps no state.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#ifndef MESSAGE_PARSER_H
#define MESSAGE_PARSER_H

#include <cstddef>
#include <cstdint>

/******************************************************************************
 Constants
******************************************************************************/
/**
 * Characters of the longest message without CR and LF: P and 7 digits.
 * message_length_max_c in gcsg_pkg.vhd is 10, it counts CR and LF too. A
 * buffer for one line needs this size.
 */
constexpr std::size_t MESSAGE_LENGTH_MAX = 8u;

/******************************************************************************
 Types
******************************************************************************/
/** @brief Which message a line is */
enum class message_type_t
{
    NOT_VALID = 0,  /**< no message of the FPGA */
    PERIOD,         /**< P: a period */
    TIMEOUT,        /**< T: no period within the limit of the FPGA */
    REPLY_READ,     /**< R: reply to a read command */
    REPLY_WRITE,    /**< W: reply to a write command, the value read back */
    REPLY_ERROR     /**< E: the command was rejected */
};

/** @brief The values of one message, a value it does not have is 0 */
struct message_values_t
{
    uint32_t period_us;  /**< PERIOD: the period, us, 0 to 9999999 */
    uint8_t reg_addr;    /**< REPLY_READ, REPLY_WRITE: register address */
    uint8_t reg_value;   /**< REPLY_READ, REPLY_WRITE: register content */
    uint8_t error_code;  /**< REPLY_ERROR: the code, 1 to 6 */
};

/******************************************************************************
 Function Declarations
******************************************************************************/
/**
 * @brief Say which message a line is and read its values
 *
 * Given a line of line_length characters, the function checks the letter,
 * the number of characters and every character. Hexadecimal digits must be
 * upper case. The line needs no zero character at its end.
 *
 * @param[in]  p_line       First character of the line, CR and LF removed.
 *                          Only line_length characters are read.
 * @param[in]  line_length  Characters of the line, 0 or more.
 * @param[out] values       The values of the message. All four are written
 *                          when the line is valid. Not written on
 *                          NOT_VALID.
 *
 * @return PERIOD, TIMEOUT, REPLY_READ, REPLY_WRITE or REPLY_ERROR: the line
 *         is this message. NOT_VALID: an empty line, no line, an unknown
 *         letter, a wrong number of characters, a wrong character or an
 *         error code that the FPGA never sends.
 *
 * @note A period of 0 is a valid message P. The gravity calculation rejects
 *       it. No state, so it may be called from any thread.
 */
message_type_t message_parser_parse(const char *p_line,
                                    std::size_t line_length,
                                    message_values_t &values);

#endif /* MESSAGE_PARSER_H */
