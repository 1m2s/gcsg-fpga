# Group top level: interface status (13 Dec 2026)

GCSG project, group 2. Top: M. Sellami. This file lists what the top
level connects today.

## 1. Blocks

| Block | Owner | State |
|---|---|---|
| Reset synchronizer | M. Sellami (Top) | in the top level |
| DataPath | A. Karki | received, in the top level |
| UART | P. Princejot | received (high active reset), in the top level |
| Registers | S. Puthur Jose | received, in the top level |
| SineGen | B. Sandhya Deep | not received |
| VGA | R. Rehman | not received |
| Image | B. Rijal | not received |

The files of each block are in `blocks/` exactly as they were sent.

## 2. What is connected

```
 rst_i ----> [rst_sync] --rst_sync_s--> rst_i of DataPath, UART and
                                        Registers

 sensor_i -> [DataPath] -- period_o --> ro_regs_i of Registers
                        -- latch_o ---> (open)

 rx_i -----> [  UART  ] -- ascii_o, rx_ready_o --> rx_data_i, rx_valid_i
 tx_o <----- [        ] <- ascii_i, start_tx_i --- tx_data_o, tx_start_o
                        -- tx_ready_o -----------> tx_busy_i
 test_o <--- [        ] <- reg_bit_i -------------- ('0', 9600 baud)

 err_o <---- [Registers] -- rw_regs_o --> (open, no SineGen)
```

The signals on the right of the UART are the ports of the Registers.

Read-only registers of the Registers block (`ro_regs_i`):

| Address | Name | Source |
|---|---|---|
| 0x8 | STATUS | constant 0 |
| 0x9 | PERIOD_0 | `period_o` bits 7 to 0 |
| 0xA | PERIOD_1 | `period_o` bits 15 to 8 |
| 0xB | PERIOD_2 | `period_o` bits 23 to 16 |
| 0xC | PERIOD_3 | `period_o` bits 31 to 24 |
| 0xD | SINE_SAMPLE | constant 0 (no SineGen) |
| 0xE, 0xF | reserved | constant 0 |

The top level has only component instances. It has no logic and no
signal assignment.
