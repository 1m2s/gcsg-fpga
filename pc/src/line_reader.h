/**
 * @file line_reader.h
 * @brief Collects the bytes of the input into lines
 *
 * The FPGA ends every message with CR LF (tx_seq_a.vhd). The module gets
 * the bytes one by one, in the order they arrive, and gives out one line at
 * each LF. The CR in front of the LF is removed. A line that is longer than
 * the longest message is dropped up to its LF and reported once. The module
 * does not know where the bytes come from, so it works the same for a
 * serial port, a file and the standard input. There is one input, so the
 * module has one state.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#ifndef LINE_READER_H
#define LINE_READER_H

#include <array>
#include <cstddef>

#include "message_parser.h"

/******************************************************************************
 Types
******************************************************************************/
/** @brief What the module answers to one byte */
enum class line_status_t
{
    NO_LINE = 0,  /**< the byte is no LF: no line ends here */
    LINE,         /**< the byte is LF: a line is complete */
    ERR_TOO_LONG  /**< the byte is LF: the line was too long, it is dropped */
};

/**
 * @brief One line of the input without CR and LF
 *
 * The text has no zero character at its end, the length says how many
 * characters belong to the line. A line has room for the longest message
 * (MESSAGE_LENGTH_MAX in message_parser.h).
 */
struct line_t
{
    std::array<char, MESSAGE_LENGTH_MAX> text;  /**< characters of the line */
    std::size_t length;  /**< characters in text, 0 to MESSAGE_LENGTH_MAX */
};

/******************************************************************************
 Function Declarations
******************************************************************************/
/**
 * @brief Start with an empty line
 *
 * Characters of a line that has not ended yet are dropped.
 *
 * @note Call it once before the first byte. One thread only.
 */
void line_reader_init();

/**
 * @brief Take the next byte of the input, at an LF give out the line
 *
 * Given a byte that is no LF, the module stores it as a character of the
 * line. Given an LF, the stored characters are one line: a CR right in
 * front of the LF is removed, the line is given out and the next line
 * starts empty. A CR at any other place stays in the line. A line without
 * a character is a line too.
 *
 * @param[in]  byte  The next byte of the input, any value.
 * @param[out] line  The line without CR and LF. Written when the return
 *                   value is LINE, not written otherwise. The characters
 *                   behind line.length keep what they held.
 *
 * @return NO_LINE: the byte is no LF. LINE: the byte is LF, line holds the
 *         line. ERR_TOO_LONG: the byte is LF and the line had more than
 *         MESSAGE_LENGTH_MAX characters, it is dropped.
 *
 * @note One thread only.
 */
line_status_t line_reader_add_byte(char byte, line_t &line);

#endif /* LINE_READER_H */