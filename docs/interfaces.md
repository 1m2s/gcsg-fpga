# Group top level: interface status (6 Dec 2026)

GCSG project, group 2. Top: M. Sellami. This file lists what the top
level connects today.

## 1. Blocks

| Block | Owner | State |
|---|---|---|
| Reset synchronizer | M. Sellami (Top) | in the top level |
| DataPath | A. Karki | received, in the top level |
| UART | P. Princejot | received (high active reset), in the top level |
| Registers | S. Puthur Jose | not received |
| SineGen | B. Sandhya Deep | not received |
| VGA | R. Rehman | not received |
| Image | B. Rijal | not received |

The files of each block are in `blocks/` exactly as they were sent.

## 2. What is connected

```
 rst_i ----> [rst_sync] --rst_sync_s--> rst_i of DataPath and UART

 sensor_i -> [DataPath] -- period_o, latch_o --> (open)

 rx_i -----> [  UART  ] -- ascii_o, rx_ready_o --> (open, no Registers)
 tx_o <----- [        ] <- ascii_i, start_tx_i --- (constants)
 test_o <--- [        ] <- reg_bit_i -------------- ('0', no Registers)
                        -- tx_ready_o -----------> (open)
```

The top level has only component instances. It has no logic and no
signal assignment.
