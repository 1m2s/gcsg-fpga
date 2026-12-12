# Code coverage

Which parts of each block the testbenches run. State of 5 Dec 2026,
branch `top`, commit 8171c33, nvc 1.23.1.

Run it with `make cover`. It prints this table and writes one report
per testbench to `sim/cover/tb_<block>/index.html`.

Each testbench counts only its own block: `tb_per_meas` counts
`per_meas_e`, not the testbench and not other blocks in it.

| Testbench | Statements | Branches | Expressions | FSM states |
|---|---|---|---|---|
| tb_baud_gen | 11 of 11 | 8 of 8 | 11 of 11 | - |
| tb_cmd_dec | 89 of 89 | 82 of 82 | 163 of 172 | 8 of 8 |
| tb_gcsg_top | - | - | - | - |
| tb_per_meas | 60 of 60 | 56 of 56 | 48 of 48 | 14 of 14 |
| tb_reg_file | 20 of 20 | 9 of 9 | 11 of 12 | - |
| tb_rst_sync | 6 of 6 | 4 of 4 | 7 of 7 | - |
| tb_sens_in | 19 of 19 | 16 of 16 | 28 of 28 | - |
| tb_sine_gen | 21 of 21 | 18 of 18 | 24 of 24 | - |
| tb_tx_seq | 78 of 78 | 74 of 74 | 83 of 83 | 16 of 16 |
| tb_uart_rx | 61 of 61 | 64 of 64 | 97 of 97 | 10 of 10 |
| tb_uart_top | 1 of 1 | - | - | - |
| tb_uart_tx | 57 of 57 | 60 of 60 | 85 of 85 | 10 of 10 |
| tb_vga_image | 37 of 37 | 16 of 16 | 34 of 34 | - |
| tb_vga_sync | 37 of 37 | 32 of 32 | 64 of 64 | - |
| all | 497 of 497 | 439 of 439 | 655 of 665 | 58 of 58 |

- Statement: an assignment or an IF was run at least once.
- Branch: an IF or a WHEN was taken at least once in each direction.
- Expression: each combination of the two sides of an AND or an OR
  was seen.
- FSM state: each state of `state_s` and `nextstate_s` was reached.
- `tb_gcsg_top` and `tb_uart_top` have no numbers or one statement:
  these blocks only connect other blocks.

## The 10 expression combinations that are not counted

| Block | Lines | Expression | Combination |
|---|---|---|---|
| cmd_dec | 169 to 170 | two of the three ANDs of `char_new_s` | left false, right true (2 times) |
| cmd_dec | 174 to 175 | `rx_valid_i = '1' AND rx_data_i = char_cr_c` | left false, right true |
| cmd_dec | 191 to 192 | character from 0 to 9 | left false, right true |
| cmd_dec | 197 to 198 | character from A to F | left false, right true |
| cmd_dec | 199 to 200 | character from a to f | left false, right true |
| cmd_dec | 197 to 200 | A to F OR a to f | left true, right false |
| cmd_dec | 241 | W OR w | left true, right false |
| cmd_dec | 244 | R OR r | left true, right false |
| reg_file | 61 | `write_enable_i = '1' AND addr_i = reg_addr_ctrl_c` | left false, right true |

All 10 are of two kinds: an AND whose left side is false, and an OR
whose left side is true. The left side already decides the result
there, and nvc 1.23.1 does not count these two kinds. In a small test
design that applies every combination they stay at 0 as well.

The testbenches do apply them. Examples: `tb_cmd_dec` T7 gives a CR
without a valid pulse (lines 174 to 175), T6 sends the characters next
to the digits (lines 191 to 200), and `tb_reg_file` T4 holds the
address of CTRL without a write pulse (line 61).

So every statement, branch and FSM state is run, and every
expression combination that the tool can count.

## What the numbers do not say

Coverage shows that a line was run, not that its result was checked.
The checks are the assertions of the testbenches, and
`docs/traceability.md` shows which test proves which requirement.
