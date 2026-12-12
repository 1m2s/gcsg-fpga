/**
 * @file main.cpp
 * @brief PC program of the GCSG project: gravity from the pendulum periods
 *
 * Call: `gcsg_pc <length in m> <port or file> [9600 or 19200]`
 *
 * The program checks its arguments, opens the input and reads it until its
 * end or until Ctrl+C. The line collector makes lines of the bytes, the
 * message parser says which message a line is and the gravity calculation
 * gets the periods. Each message prints one line. At the end the program
 * prints how many messages of each kind came.
 *
 * The input is a serial port, a file or the standard input (/dev/stdin). A
 * serial port is set to raw mode, 8N1 and the baud rate (serial_port.h). A
 * file and the standard input are read as they are, the baud rate is not
 * used for them.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include <array>
#include <cerrno>
#include <cinttypes>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include <signal.h>
#include <unistd.h>

#include "gravity_calc.h"
#include "line_reader.h"
#include "message_parser.h"
#include "serial_port.h"

/******************************************************************************
 Constants
******************************************************************************/
/* Places of the arguments in argv, place 0 is the name of the program */
static constexpr int ARG_INDEX_LENGTH = 1;
static constexpr int ARG_INDEX_INPUT = 2;
static constexpr int ARG_INDEX_BAUD = 3;

/* Entries of argv without and with the baud rate */
static constexpr int ARG_COUNT_WITHOUT_BAUD = 3;
static constexpr int ARG_COUNT_WITH_BAUD = 4;

/*
 * The two baud rates of serial_port.h as text, as they are typed on the
 * command line
 */
static constexpr char BAUD_TEXT_RESET[] = "9600";
static constexpr char BAUD_TEXT_FAST[] = "19200";

/*
 * Bytes that one read takes at most. A message has 10 bytes at most with
 * CR and LF, so a few messages fit. The size changes no result.
 */
static constexpr std::size_t READ_BUFFER_SIZE = 64u;

/* Number of the input as long as it is not open, open never gives it */
static constexpr int INPUT_FD_NOT_OPEN = -1;

/* The two values of the flag that Ctrl+C sets */
static constexpr sig_atomic_t STOP_NOT_REQUESTED = 0;
static constexpr sig_atomic_t STOP_REQUESTED = 1;

/******************************************************************************
 Types
******************************************************************************/
/** @brief What the check of the arguments answers */
enum class args_status_t
{
    OK = 0,      /**< all arguments are valid */
    ERR_COUNT,   /**< too few or too many arguments */
    ERR_LENGTH,  /**< the length is not a number */
    ERR_BAUD     /**< the baud rate is not 9600 or 19200 */
};

/** @brief The arguments of the program after the check */
struct program_args_t
{
    double length_m;           /**< pendulum length, m */
    const char *p_input_name;  /**< serial port or file, the text in argv */
    uint32_t baud_rate;        /**< 9600 or 19200, bit/s */
};

/** @brief How the run on the input ended */
enum class run_status_t
{
    OK = 0,      /**< the input was read to its end or to Ctrl+C */
    ERR_SIGNAL,  /**< Ctrl+C could not be set up */
    ERR_OPEN,    /**< the input could not be opened or not be set up */
    ERR_READ,    /**< a read from the input failed */
    ERR_CLOSE    /**< the input could not be closed */
};

/** @brief How many lines of each kind came since the start */
struct message_counts_t
{
    uint32_t period_count;   /**< messages P that were used */
    uint32_t timeout_count;  /**< messages T */
    uint32_t reply_count;    /**< messages R, W and E */
    uint32_t ignored_count;  /**< no message, too long, or a period of 0 */
};

/******************************************************************************
 Private Data
******************************************************************************/
/*
 * STOP_REQUESTED after Ctrl+C. Written by: main_handle_sigint, the system
 * calls it at any moment. Read by: main_read_input and main_run. Protected
 * by: its type. A write of sig_atomic_t is never half done when the handler
 * comes, and volatile makes the loop read the variable every time.
 */
static volatile sig_atomic_t s_stop_request = STOP_NOT_REQUESTED;

/******************************************************************************
 Private Function Declarations
******************************************************************************/
/**
 * @brief Print how the program is called
 */
static void main_print_usage();

/**
 * @brief Print which argument is wrong
 *
 * @param status Answer of main_read_args. ERR_COUNT prints nothing, the
 *               usage text says it all.
 */
static void main_print_args_error(args_status_t status);

/**
 * @brief Turn the text of the length into a number
 *
 * The whole text must be one number with a decimal point, for example
 * 0.56. The range of the length is checked later by gravity_calc_init.
 *
 * @param[in]  p_text    Text of the argument, ends with a zero character.
 * @param[out] length_m  The number, m. Not written on an error.
 *
 * @return OK or ERR_LENGTH.
 */
static args_status_t main_parse_length(const char *p_text, double &length_m);

/**
 * @brief Turn the text of the baud rate into a number
 *
 * @param[in]  p_text     Text of the argument, ends with a zero character.
 * @param[out] baud_rate  9600 or 19200, bit/s. Not written on an error.
 *
 * @return OK or ERR_BAUD.
 */
static args_status_t main_parse_baud(const char *p_text, uint32_t &baud_rate);

/**
 * @brief Check the number of arguments and read each of them
 *
 * @param[in]  argc  Number of entries in argv.
 * @param[in]  argv  The arguments as text, entry 0 is the program name.
 * @param[out] args  The arguments as values. The baud rate is 9600 when it
 *                   is not given. Only valid when the return value is OK.
 *
 * @return OK, or the first error that was found.
 */
static args_status_t main_read_args(int argc, const char *const argv[],
                                    program_args_t &args);

/**
 * @brief Handler of the signal SIGINT, which Ctrl+C sends
 *
 * The system calls it in the middle of whatever the program does, so it
 * only sets the flag s_stop_request. A read that waits for bytes ends then
 * with the error EINTR.
 *
 * @param signal_number  The signal, always SIGINT. Not used.
 */
static void main_handle_sigint(int signal_number);

/**
 * @brief Tell the system to call main_handle_sigint at Ctrl+C
 *
 * Without it Ctrl+C stops the program at once and the counts are lost.
 *
 * @return true: the handler is set. false: a system call failed, errno
 *         holds the reason.
 */
static bool main_install_sigint();

/**
 * @brief Give one period to the gravity calculation and print its answer
 *
 * @param[in]     period_us  Period from a message P, us, 0 to 9999999.
 * @param[in,out] counts     period_count goes up by 1, or ignored_count
 *                           when the period is 0.
 */
static void main_handle_period(uint32_t period_us, message_counts_t &counts);

/**
 * @brief Find out which message a line is, act on it, print and count
 *
 * A period goes to the gravity calculation. A timeout deletes the stored
 * periods. A reply is only printed. A line that is no message prints
 * nothing.
 *
 * @param[in]     line    One line without CR and LF.
 * @param[in,out] counts  The count of this kind of line goes up by 1.
 */
static void main_handle_line(const line_t &line, message_counts_t &counts);

/**
 * @brief Give bytes of the input to the line collector, handle each line
 *
 * @param[in]     p_bytes     First byte. Only byte_count bytes are read.
 * @param[in]     byte_count  Bytes that the read has given, 1 or more.
 * @param[in,out] counts      Counts of the lines that end in these bytes.
 */
static void main_handle_bytes(const char *p_bytes, std::size_t byte_count,
                              message_counts_t &counts);

/**
 * @brief Read the input until its end, until Ctrl+C or until an error
 *
 * @param[in]     input_fd  Number of the open input, from open.
 * @param[in,out] counts    Counts of the lines that were read.
 *
 * @return OK: the input has ended or Ctrl+C was pressed. ERR_READ: a read
 *         failed, the reason is printed.
 *
 * @note Blocks until the input has ended or Ctrl+C is pressed.
 */
static run_status_t main_read_input(int input_fd, message_counts_t &counts);

/**
 * @brief Print how many lines of each kind came
 *
 * @param counts  The four counts.
 */
static void main_print_summary(const message_counts_t &counts);

/**
 * @brief Open the input, print the settings or the reason of an error
 *
 * A serial port is set up by serial_port_open. The first line of the
 * program says what the input is: a serial port with its baud rate, or no
 * serial port.
 *
 * @param[in]  args      The checked arguments.
 * @param[out] input_fd  Number of the open input, for read and close.
 *                       Written when the return value is true.
 *
 * @return true: the input is open. false: it is not, the reason is
 *         printed.
 */
static bool main_open_input(const program_args_t &args, int &input_fd);

/**
 * @brief Open the input, read it to its end, print the summary, close it
 *
 * @param args  The checked arguments. gravity_calc_init has already got
 *              the length.
 *
 * @return OK, or the first error. The reason of an error is printed.
 *
 * @note Blocks until the input has ended or Ctrl+C is pressed.
 */
static run_status_t main_run(const program_args_t &args);

/******************************************************************************
 Function Definitions
******************************************************************************/
/*
 * F1: the return value of every print is dropped with (void). A print that
 * fails loses one line on the console, no value of the program depends on
 * it.
 */

/**
 * @brief Check the arguments, set the length and read the input
 *
 * A wrong argument or a length that gravity_calc_init rejects ends the
 * program with the usage text. Otherwise main_run opens the input, reads
 * it until its end or until Ctrl+C and prints the summary.
 *
 * @param[in] argc  Number of entries in argv.
 * @param[in] argv  The arguments as text, entry 0 is the program name.
 *
 * @return EXIT_SUCCESS: the input was read to its end or to Ctrl+C.
 *         EXIT_FAILURE: an argument is wrong, the length is outside the
 *         range, or the run on the input failed.
 */
int main(int argc, char *argv[])
{
    int exit_code = EXIT_FAILURE;
    program_args_t args = {0.0, nullptr, SERIAL_BAUD_RATE_RESET};

    const args_status_t args_status = main_read_args(argc, argv, args);

    if (args_status != args_status_t::OK)
    {
        main_print_args_error(args_status);
        main_print_usage();
    }
    else if (gravity_calc_init(args.length_m) != gravity_status_t::OK)
    {
        (void)std::fprintf(stderr,
                           "The length must be above 0 and at most %.1f m.\n",
                           GRAVITY_LENGTH_MAX_M);
        main_print_usage();
    }
    else if (main_run(args) == run_status_t::OK)
    {
        exit_code = EXIT_SUCCESS;
    }
    else
    {
        /* main_run has printed the reason, the program returns an error */
    }

    return exit_code;
}

static void main_print_usage()
{
    (void)std::fprintf(stderr,
                       "Usage:   gcsg_pc <length in m> <port or file> "
                       "[9600 or 19200]\n"
                       "Example: gcsg_pc 0.56 /dev/ttyUSB0 9600\n");
}

static void main_print_args_error(args_status_t status)
{
    switch (status)
    {
        case args_status_t::ERR_LENGTH:
            (void)std::fprintf(stderr,
                               "The length is not a number. Use a decimal "
                               "point, for example 0.56.\n");
            break;

        case args_status_t::ERR_BAUD:
            (void)std::fprintf(stderr,
                               "The baud rate must be 9600 or 19200.\n");
            break;

        case args_status_t::OK:
        case args_status_t::ERR_COUNT:
        default:
            /* F5: nothing to add, the caller prints the usage text */
            break;
    }
}

static args_status_t main_parse_length(const char *p_text, double &length_m)
{
    args_status_t status = args_status_t::ERR_LENGTH;
    char *p_end = nullptr;

    /* strtod reports a number that is too large for double only in errno */
    errno = 0;
    const double value = std::strtod(p_text, &p_end);

    /*
     * F3: valid when strtod has read at least one character, nothing is
     * left behind the number and the number fits into double
     */
    if ((p_end != p_text) && (*p_end == '\0') && (errno == 0))
    {
        length_m = value;
        status = args_status_t::OK;
    }

    return status;
}

static args_status_t main_parse_baud(const char *p_text, uint32_t &baud_rate)
{
    args_status_t status = args_status_t::ERR_BAUD;

    /* strcmp returns 0 when the two texts are the same */
    if (std::strcmp(p_text, BAUD_TEXT_RESET) == 0)
    {
        baud_rate = SERIAL_BAUD_RATE_RESET;
        status = args_status_t::OK;
    }
    else if (std::strcmp(p_text, BAUD_TEXT_FAST) == 0)
    {
        baud_rate = SERIAL_BAUD_RATE_FAST;
        status = args_status_t::OK;
    }
    else
    {
        /* any other text: the status stays ERR_BAUD */
    }

    return status;
}

static args_status_t main_read_args(int argc, const char *const argv[],
                                    program_args_t &args)
{
    args_status_t status = args_status_t::ERR_COUNT;

    /* B7: argv is read only at places that argc says exist */
    if ((argc == ARG_COUNT_WITHOUT_BAUD) || (argc == ARG_COUNT_WITH_BAUD))
    {
        args.p_input_name = argv[ARG_INDEX_INPUT];
        args.baud_rate = SERIAL_BAUD_RATE_RESET;
        status = main_parse_length(argv[ARG_INDEX_LENGTH], args.length_m);

        if ((status == args_status_t::OK) && (argc == ARG_COUNT_WITH_BAUD))
        {
            status = main_parse_baud(argv[ARG_INDEX_BAUD], args.baud_rate);
        }
    }

    return status;
}

static void main_handle_sigint(int signal_number)
{
    /* The system gives the number of the signal, the handler needs none */
    (void)signal_number;

    s_stop_request = STOP_REQUESTED;
}

static bool main_install_sigint()
{
    bool is_installed = false;
    struct sigaction action = {};

    action.sa_handler = main_handle_sigint;

    /*
     * No flag is set. So a read that waits when Ctrl+C comes is not started
     * again by the system: it ends with EINTR and the loop sees the flag.
     */
    action.sa_flags = 0;

    /* No other signal is held back while the handler runs */
    const int mask_result = sigemptyset(&action.sa_mask);

    /* F1: both calls return 0 when they worked */
    if (mask_result == 0)
    {
        const int action_result = sigaction(SIGINT, &action, nullptr);

        is_installed = (action_result == 0);
    }

    return is_installed;
}

static void main_handle_period(uint32_t period_us, message_counts_t &counts)
{
    gravity_result_t result = {0.0, 0.0};

    switch (gravity_calc_add_period(period_us, result))
    {
        case gravity_status_t::NO_VALUE_YET:
            /* First period after the start or after a timeout: no g yet */
            (void)std::printf("T = %.6f s\n", result.period_s);
            ++counts.period_count;
            break;

        case gravity_status_t::OK:
            (void)std::printf("T = %.6f s, g = %.3f m/s2\n", result.period_s,
                              result.gravity_m_s2);
            ++counts.period_count;
            break;

        case gravity_status_t::ERR_PERIOD:
        case gravity_status_t::ERR_LENGTH:
        default:
            /* F5, A9: a period of 0 gives no g, the line is not used */
            ++counts.ignored_count;
            break;
    }
}

static void main_handle_line(const line_t &line, message_counts_t &counts)
{
    message_values_t values = {0u, 0u, 0u, 0u};

    /* A2: the casts turn uint8_t into the type that printf reads for %X */
    switch (message_parser_parse(line.text.data(), line.length, values))
    {
        case message_type_t::PERIOD:
            main_handle_period(values.period_us, counts);
            break;

        case message_type_t::TIMEOUT:
            /* Periods from before a timeout must not be mixed with new ones */
            gravity_calc_clear_periods();
            (void)std::printf("Timeout, the periods are deleted\n");
            ++counts.timeout_count;
            break;

        case message_type_t::REPLY_READ:
            (void)std::printf("Reply R: register 0x%02X holds 0x%02X\n",
                              static_cast<unsigned int>(values.reg_addr),
                              static_cast<unsigned int>(values.reg_value));
            ++counts.reply_count;
            break;

        case message_type_t::REPLY_WRITE:
            (void)std::printf("Reply W: register 0x%02X holds 0x%02X\n",
                              static_cast<unsigned int>(values.reg_addr),
                              static_cast<unsigned int>(values.reg_value));
            ++counts.reply_count;
            break;

        case message_type_t::REPLY_ERROR:
            (void)std::printf("Reply E: error code %u, command rejected\n",
                              static_cast<unsigned int>(values.error_code));
            ++counts.reply_count;
            break;

        case message_type_t::NOT_VALID:
        default:
            /* F5: no message of the FPGA, counted and not printed */
            ++counts.ignored_count;
            break;
    }
}

static void main_handle_bytes(const char *p_bytes, std::size_t byte_count,
                              message_counts_t &counts)
{
    line_t line = {{}, 0u};

    for (std::size_t index = 0u; index < byte_count; ++index)
    {
        switch (line_reader_add_byte(p_bytes[index], line))
        {
            case line_status_t::LINE:
                main_handle_line(line, counts);
                break;

            case line_status_t::ERR_TOO_LONG:
                /* Longer than any message, so it is no message */
                ++counts.ignored_count;
                break;

            case line_status_t::NO_LINE:
            default:
                /* F5: the line goes on with the next byte */
                break;
        }
    }
}

static run_status_t main_read_input(int input_fd, message_counts_t &counts)
{
    run_status_t status = run_status_t::OK;
    bool is_reading = true;
    std::array<char, READ_BUFFER_SIZE> buffer = {};

    while (is_reading && (s_stop_request == STOP_NOT_REQUESTED))
    {
        /* B3: read gets the size of the buffer and never writes more */
        const ssize_t read_result =
            read(input_fd, buffer.data(), buffer.size());

        if (read_result > 0)
        {
            /* A4: above 0, so the number of bytes fits an unsigned type */
            main_handle_bytes(buffer.data(),
                              static_cast<std::size_t>(read_result), counts);
        }
        else if (read_result == 0)
        {
            /* End of a file. A serial port has no end, it waits for bytes */
            is_reading = false;
        }
        else if (errno == EINTR)
        {
            /* A signal ended the read, the loop condition checks the flag */
        }
        else
        {
            (void)std::fprintf(stderr, "The input cannot be read: %s\n",
                               std::strerror(errno));
            status = run_status_t::ERR_READ;
            is_reading = false;
        }
    }

    return status;
}

static void main_print_summary(const message_counts_t &counts)
{
    (void)std::printf("Periods: %" PRIu32 ", timeouts: %" PRIu32
                      ", replies: %" PRIu32 ", ignored lines: %" PRIu32 "\n",
                      counts.period_count, counts.timeout_count,
                      counts.reply_count, counts.ignored_count);
}

static bool main_open_input(const program_args_t &args, int &input_fd)
{
    bool is_open = false;

    switch (serial_port_open(args.p_input_name, args.baud_rate, input_fd))
    {
        case serial_status_t::OK:
            (void)std::printf("Length %.4f m, input %s, serial port at %"
                              PRIu32 " baud\n",
                              args.length_m, args.p_input_name,
                              args.baud_rate);
            is_open = true;
            break;

        case serial_status_t::NOT_A_PORT:
            /* A file or the standard input: the baud rate is not used */
            (void)std::printf("Length %.4f m, input %s, no serial port\n",
                              args.length_m, args.p_input_name);
            is_open = true;
            break;

        case serial_status_t::ERR_OPEN:
            (void)std::fprintf(stderr, "The input %s cannot be opened: %s\n",
                               args.p_input_name, std::strerror(errno));
            break;

        case serial_status_t::ERR_SETUP:
            (void)std::fprintf(stderr,
                               "The serial port %s cannot be set up: %s\n",
                               args.p_input_name, std::strerror(errno));
            break;

        case serial_status_t::ERR_NOT_SET:
            (void)std::fprintf(stderr,
                               "The serial port %s does not take 8N1 and %"
                               PRIu32 " baud\n",
                               args.p_input_name, args.baud_rate);
            break;

        case serial_status_t::ERR_BAUD:
        default:
            /* F5: main_parse_baud lets only 9600 and 19200 through */
            (void)std::fprintf(stderr,
                               "The baud rate must be 9600 or 19200.\n");
            break;
    }

    return is_open;
}

static run_status_t main_run(const program_args_t &args)
{
    run_status_t status = run_status_t::OK;
    message_counts_t counts = {0u, 0u, 0u, 0u};
    int input_fd = INPUT_FD_NOT_OPEN;

    line_reader_init();

    if (!main_install_sigint())
    {
        (void)std::fprintf(stderr, "Ctrl+C cannot be set up: %s\n",
                           std::strerror(errno));
        status = run_status_t::ERR_SIGNAL;
    }
    else if (!main_open_input(args, input_fd))
    {
        status = run_status_t::ERR_OPEN;
    }
    else
    {
        status = main_read_input(input_fd, counts);

        /* The terminal shows ^C and stays in that line */
        if (s_stop_request != STOP_NOT_REQUESTED)
        {
            (void)std::printf("\n");
        }

        main_print_summary(counts);

        /* F1: the first error is kept, an error of close comes last */
        if ((close(input_fd) != 0) && (status == run_status_t::OK))
        {
            (void)std::fprintf(stderr, "The input cannot be closed: %s\n",
                               std::strerror(errno));
            status = run_status_t::ERR_CLOSE;
        }
    }

    return status;
}
