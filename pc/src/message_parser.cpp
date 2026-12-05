/**
 * @file message_parser.cpp
 * @brief Implementation of the message parser
 *
 * The first character chooses the message. Each message has one fixed
 * number of digits, so the number is checked first and the digits are read
 * after it. The values go into a local copy, and the caller's values are
 * written only when the whole line is valid. The constants have the names
 * and the values of gcsg_pkg.vhd. The public function is documented in
 * message_parser.h.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include "message_parser.h"

/******************************************************************************
 Constants
******************************************************************************/
/* First character of each message (char_upper_*_c in gcsg_pkg.vhd) */
static constexpr char CHAR_UPPER_P = 'P';
static constexpr char CHAR_UPPER_T = 'T';
static constexpr char CHAR_UPPER_R = 'R';
static constexpr char CHAR_UPPER_W = 'W';
static constexpr char CHAR_UPPER_E = 'E';

/* First and last character of the digits 0 to 9 and of the digits A to F */
static constexpr char CHAR_0 = '0';
static constexpr char CHAR_9 = '9';
static constexpr char CHAR_UPPER_A = 'A';
static constexpr char CHAR_UPPER_F = 'F';

/* Value of the digit A, the digits B to F follow it */
static constexpr uint32_t HEX_VALUE_OF_A = 10u;

/* Values that one digit can have in a decimal and in a hexadecimal number */
static constexpr uint32_t BASE_DECIMAL = 10u;
static constexpr uint32_t BASE_HEX = 16u;

/* Characters before the digits: the letter */
static constexpr std::size_t LETTER_COUNT = 1u;

/* Digits of the message P (bcd_digit_count_c) */
static constexpr std::size_t PERIOD_DIGIT_COUNT = 7u;

/* Digits of the address in the messages R and W (command_addr_digits_c) */
static constexpr std::size_t ADDR_DIGIT_COUNT = 2u;

/* Digits of the value in the messages R and W */
static constexpr std::size_t VALUE_DIGIT_COUNT = 2u;

/* Digits of the messages R and W (reply_digit_count_c) */
static constexpr std::size_t REPLY_DIGIT_COUNT =
    ADDR_DIGIT_COUNT + VALUE_DIGIT_COUNT;

/* Digits of the message E (error_digit_count_c) */
static constexpr std::size_t ERROR_DIGIT_COUNT = 1u;

/* Error codes that the FPGA sends (error_code_*_c), the codes 1 to 6 */
static constexpr uint32_t ERROR_CODE_UNKNOWN = 1u;
static constexpr uint32_t ERROR_CODE_SYNTAX = 2u;
static constexpr uint32_t ERROR_CODE_TOO_LONG = 3u;
static constexpr uint32_t ERROR_CODE_ADDRESS = 4u;
static constexpr uint32_t ERROR_CODE_RANGE = 5u;
static constexpr uint32_t ERROR_CODE_READ_ONLY = 6u;

/* The longest message is P, the header gives its length to other modules */
static_assert(MESSAGE_LENGTH_MAX == (LETTER_COUNT + PERIOD_DIGIT_COUNT),
              "MESSAGE_LENGTH_MAX must be the length of the message P");

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief Value of one digit character
 *
 * @param[in]  character  The character from the line.
 * @param[out] digit      0 to 9 for the characters 0 to 9, 10 to 15 for A
 *                        to F. Not written when the return value is false.
 *
 * @return true: the character is 0 to 9 or A to F. false: any other
 *         character, also a to f.
 */
static bool message_parser_digit_value(char character, uint32_t &digit);

/**
 * @brief Read a number from digit characters, the highest digit first
 *
 * @param[in]  p_digits     First digit character. The caller has checked
 *                          that digit_count characters are there.
 * @param[in]  digit_count  Digits to read, 1 to 7. A number of 7 decimal
 *                          digits is 9999999 at most and fits uint32_t.
 * @param[in]  base         BASE_DECIMAL or BASE_HEX.
 * @param[out] number       The number. Only valid when the return value is
 *                          true.
 *
 * @return true: every character is a digit of this base. false: at least
 *         one character is not.
 */
static bool message_parser_read_number(const char *p_digits,
                                       std::size_t digit_count,
                                       uint32_t base, uint32_t &number);

/**
 * @brief Read the digits of a message P
 *
 * @param[in]  p_digits     First character after the letter.
 * @param[in]  digit_count  Characters after the letter.
 * @param[out] values       period_us is written when the return value is
 *                          true.
 *
 * @return true: 7 decimal digits follow the letter. false: anything else.
 */
static bool message_parser_read_period(const char *p_digits,
                                       std::size_t digit_count,
                                       message_values_t &values);

/**
 * @brief Read the digits of a message R or W
 *
 * @param[in]  p_digits     First character after the letter.
 * @param[in]  digit_count  Characters after the letter.
 * @param[out] values       reg_addr and reg_value are written when the
 *                          return value is true.
 *
 * @return true: 4 hexadecimal digits follow the letter. false: anything
 *         else.
 */
static bool message_parser_read_reply(const char *p_digits,
                                      std::size_t digit_count,
                                      message_values_t &values);

/**
 * @brief Read the digit of a message E
 *
 * @param[in]  p_digits     First character after the letter.
 * @param[in]  digit_count  Characters after the letter.
 * @param[out] values       error_code is written when the return value is
 *                          true.
 *
 * @return true: one digit follows the letter and it is 1 to 6.
 *         false: anything else.
 */
static bool message_parser_read_error(const char *p_digits,
                                      std::size_t digit_count,
                                      message_values_t &values);

/**
 * @brief Choose the message by its letter and read its digits
 *
 * @param[in]  letter       First character of the line.
 * @param[in]  p_digits     First character after the letter.
 * @param[in]  digit_count  Characters after the letter, 0 or more.
 * @param[out] values       The values of the message, all 0 before the
 *                          call. Only valid when the return value is not
 *                          NOT_VALID.
 *
 * @return The message, or NOT_VALID for an unknown letter, a wrong number
 *         of characters, a wrong character or a wrong error code.
 */
static message_type_t message_parser_read_message(char letter,
                                                  const char *p_digits,
                                                  std::size_t digit_count,
                                                  message_values_t &values);

/******************************************************************************
 Function Definitions
******************************************************************************/
message_type_t message_parser_parse(const char *p_line,
                                    std::size_t line_length,
                                    message_values_t &values)
{
    message_type_t type = message_type_t::NOT_VALID;
    message_values_t new_values = {0u, 0u, 0u, 0u};

    /* F3, B7: the letter is read only when a line with a letter is there */
    if ((p_line != nullptr) && (line_length >= LETTER_COUNT))
    {
        type = message_parser_read_message(p_line[0], &p_line[LETTER_COUNT],
                                           line_length - LETTER_COUNT,
                                           new_values);
    }

    /* A line that is not valid leaves the caller's values as they are */
    if (type != message_type_t::NOT_VALID)
    {
        values = new_values;
    }

    return type;
}

static bool message_parser_digit_value(char character, uint32_t &digit)
{
    bool is_digit = true;

    if ((character >= CHAR_0) && (character <= CHAR_9))
    {
        digit = static_cast<uint32_t>(character - CHAR_0);
    }
    else if ((character >= CHAR_UPPER_A) && (character <= CHAR_UPPER_F))
    {
        digit = static_cast<uint32_t>(character - CHAR_UPPER_A) +
                HEX_VALUE_OF_A;
    }
    else
    {
        is_digit = false;
    }

    return is_digit;
}

static bool message_parser_read_number(const char *p_digits,
                                       std::size_t digit_count,
                                       uint32_t base, uint32_t &number)
{
    bool is_valid = true;

    number = 0u;

    for (std::size_t index = 0u; index < digit_count; ++index)
    {
        uint32_t digit = 0u;

        /* F3: A to F are digits only in a hexadecimal number */
        if (message_parser_digit_value(p_digits[index], digit) &&
            (digit < base))
        {
            /* The digits so far move one place up, the new one is added */
            number = (number * base) + digit;
        }
        else
        {
            is_valid = false;
        }
    }

    return is_valid;
}

static bool message_parser_read_period(const char *p_digits,
                                       std::size_t digit_count,
                                       message_values_t &values)
{
    bool is_valid = false;
    uint32_t period_us = 0u;

    /* B7: the digits are read only when exactly 7 characters are there */
    if ((digit_count == PERIOD_DIGIT_COUNT) &&
        message_parser_read_number(p_digits, PERIOD_DIGIT_COUNT, BASE_DECIMAL,
                                   period_us))
    {
        values.period_us = period_us;
        is_valid = true;
    }

    return is_valid;
}

static bool message_parser_read_reply(const char *p_digits,
                                      std::size_t digit_count,
                                      message_values_t &values)
{
    bool is_valid = false;
    uint32_t reg_addr = 0u;
    uint32_t reg_value = 0u;

    /* B7: the digits are read only when exactly 4 characters are there */
    if (digit_count == REPLY_DIGIT_COUNT)
    {
        /* Two digits of the address, then two digits of the value */
        const bool is_addr_valid = message_parser_read_number(
            p_digits, ADDR_DIGIT_COUNT, BASE_HEX, reg_addr);
        const bool is_value_valid = message_parser_read_number(
            &p_digits[ADDR_DIGIT_COUNT], VALUE_DIGIT_COUNT, BASE_HEX,
            reg_value);

        if (is_addr_valid && is_value_valid)
        {
            /* A4: two hexadecimal digits are 255 at most, so they fit */
            values.reg_addr = static_cast<uint8_t>(reg_addr);
            values.reg_value = static_cast<uint8_t>(reg_value);
            is_valid = true;
        }
    }

    return is_valid;
}

static bool message_parser_read_error(const char *p_digits,
                                      std::size_t digit_count,
                                      message_values_t &values)
{
    bool is_valid = false;
    uint32_t error_code = 0u;

    /* B7: the digit is read only when exactly 1 character is there */
    if ((digit_count == ERROR_DIGIT_COUNT) &&
        message_parser_read_number(p_digits, ERROR_DIGIT_COUNT, BASE_DECIMAL,
                                   error_code))
    {
        switch (error_code)
        {
            case ERROR_CODE_UNKNOWN:
            case ERROR_CODE_SYNTAX:
            case ERROR_CODE_TOO_LONG:
            case ERROR_CODE_ADDRESS:
            case ERROR_CODE_RANGE:
            case ERROR_CODE_READ_ONLY:
                /* A4: one decimal digit is 9 at most, so it fits */
                values.error_code = static_cast<uint8_t>(error_code);
                is_valid = true;
                break;

            default:
                /* F5: the FPGA never sends 0, 7, 8 or 9 */
                break;
        }
    }

    return is_valid;
}

static message_type_t message_parser_read_message(char letter,
                                                  const char *p_digits,
                                                  std::size_t digit_count,
                                                  message_values_t &values)
{
    message_type_t type = message_type_t::NOT_VALID;

    switch (letter)
    {
        case CHAR_UPPER_P:
            if (message_parser_read_period(p_digits, digit_count, values))
            {
                type = message_type_t::PERIOD;
            }
            break;

        case CHAR_UPPER_T:
            /* The message T has no digit */
            if (digit_count == 0u)
            {
                type = message_type_t::TIMEOUT;
            }
            break;

        case CHAR_UPPER_R:
            if (message_parser_read_reply(p_digits, digit_count, values))
            {
                type = message_type_t::REPLY_READ;
            }
            break;

        case CHAR_UPPER_W:
            if (message_parser_read_reply(p_digits, digit_count, values))
            {
                type = message_type_t::REPLY_WRITE;
            }
            break;

        case CHAR_UPPER_E:
            if (message_parser_read_error(p_digits, digit_count, values))
            {
                type = message_type_t::REPLY_ERROR;
            }
            break;

        default:
            /* F5: the FPGA sends no other letter, the line is not valid */
            break;
    }

    return type;
}
