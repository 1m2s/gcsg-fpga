/**
 * @file line_reader.cpp
 * @brief Implementation of the line collector
 *
 * The characters of the line that is not complete yet stand in a
 * file-static buffer. The buffer has room for the longest message and the
 * CR behind it. A character that does not fit is not stored, a flag keeps
 * that the line is too long. At the LF the CR is taken off, the line is
 * copied to the caller and the buffer starts empty again. The public
 * functions are documented in line_reader.h.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include "line_reader.h"

/******************************************************************************
 Constants
******************************************************************************/
/* The two characters that end a message (char_cr_c, char_lf_c) */
static constexpr char CHAR_CR = '\r';
static constexpr char CHAR_LF = '\n';

/* Characters between the last character of a message and the LF: the CR */
static constexpr std::size_t CR_COUNT = 1u;

/* The buffer holds the longest message and its CR, the LF is never stored */
static constexpr std::size_t LINE_BUFFER_SIZE = MESSAGE_LENGTH_MAX + CR_COUNT;

/******************************************************************************
 Private Data
******************************************************************************/
/*
 * All three are written by line_reader_init and line_reader_add_byte and
 * read by line_reader_add_byte. The program has one thread, so nothing
 * protects them.
 */

/* Characters of the line since the last LF, a CR is stored like any other */
static std::array<char, LINE_BUFFER_SIZE> s_buffer = {};

/* Characters that are stored: 0 to LINE_BUFFER_SIZE */
static std::size_t s_stored_count = 0u;

/* true: a character of this line did not fit into the buffer */
static bool s_is_too_long = false;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief Store one character of the line that is not complete yet
 *
 * A character that does not fit is dropped and the line is marked as too
 * long.
 *
 * @param character  The byte from the input, no LF.
 */
static void line_reader_store(char character);

/**
 * @brief End the line at an LF and start the next one
 *
 * @param[out] line  The stored characters without the CR in front of the
 *                   LF. Written when the return value is LINE.
 *
 * @return LINE, or ERR_TOO_LONG when the line had more than
 *         MESSAGE_LENGTH_MAX characters.
 */
static line_status_t line_reader_end_line(line_t &line);

/******************************************************************************
 Function Definitions
******************************************************************************/
void line_reader_init()
{
    s_stored_count = 0u;
    s_is_too_long = false;
}

line_status_t line_reader_add_byte(char byte, line_t &line)
{
    line_status_t status = line_status_t::NO_LINE;

    if (byte == CHAR_LF)
    {
        status = line_reader_end_line(line);
    }
    else
    {
        line_reader_store(byte);
    }

    return status;
}

static void line_reader_store(char character)
{
    /* B3: the buffer is written only at a place that it has */
    if (s_stored_count < s_buffer.size())
    {
        s_buffer[s_stored_count] = character;
        ++s_stored_count;
    }
    else
    {
        /* The rest of the line is dropped up to its LF */
        s_is_too_long = true;
    }
}

static line_status_t line_reader_end_line(line_t &line)
{
    line_status_t status = line_status_t::ERR_TOO_LONG;
    std::size_t length = s_stored_count;

    /* The FPGA sends CR LF: only the CR right in front of the LF goes */
    if ((length > 0u) && (s_buffer[length - 1u] == CHAR_CR))
    {
        --length;
    }

    /*
     * B3: a line without a CR can fill the place of the CR, so the length
     * is checked again before the copy
     */
    if ((!s_is_too_long) && (length <= line.text.size()))
    {
        for (std::size_t index = 0u; index < length; ++index)
        {
            line.text[index] = s_buffer[index];
        }

        line.length = length;
        status = line_status_t::LINE;
    }

    /* The next line starts empty, also after a line that was too long */
    s_stored_count = 0u;
    s_is_too_long = false;

    return status;
}