/**
 * @file main.cpp
 * @brief PC program of the GCSG project: gravity from the pendulum periods
 *
 * Call: gcsg_pc <length in m> <port or file> [9600 or 19200]
 *
 * At this stage the program checks its arguments, stores the pendulum
 * length in the gravity calculation and prints the settings. It does not
 * open the port or the file yet.
 *
 * Target: Linux and macOS, C++17.
 *
 * @author M.Sellami
 * @date 2026-12-05
 *
 */
#include <cerrno>
#include <cinttypes>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "gravity_calc.h"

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
 * Baud rates of the FPGA: 9600 after a reset, 19200 when bit 1 of CTRL is
 * '1' (ctrl_baud_bit_c in gcsg_pkg.vhd)
 */
static constexpr uint32_t BAUD_RATE_RESET = 9600u;
static constexpr uint32_t BAUD_RATE_FAST = 19200u;

/* The same two rates as text, as they are typed on the command line */
static constexpr char BAUD_TEXT_RESET[] = "9600";
static constexpr char BAUD_TEXT_FAST[] = "19200";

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

/******************************************************************************
 Function Definitions
******************************************************************************/
/*
 * F1: the return value of every print is dropped with (void). A print that
 * fails loses one line on the console, no value of the program depends on
 * it.
 */

int main(int argc, char *argv[])
{
    int exit_code = EXIT_FAILURE;
    program_args_t args = {0.0, nullptr, BAUD_RATE_RESET};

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
    else
    {
        (void)std::printf("Length %.4f m, input %s, %" PRIu32 " baud\n",
                          args.length_m, args.p_input_name, args.baud_rate);
        exit_code = EXIT_SUCCESS;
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
        baud_rate = BAUD_RATE_RESET;
        status = args_status_t::OK;
    }
    else if (std::strcmp(p_text, BAUD_TEXT_FAST) == 0)
    {
        baud_rate = BAUD_RATE_FAST;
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
        args.baud_rate = BAUD_RATE_RESET;
        status = main_parse_length(argv[ARG_INDEX_LENGTH], args.length_m);

        if ((status == args_status_t::OK) && (argc == ARG_COUNT_WITH_BAUD))
        {
            status = main_parse_baud(argv[ARG_INDEX_BAUD], args.baud_rate);
        }
    }

    return status;
}
