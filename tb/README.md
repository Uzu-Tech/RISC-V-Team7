# tb

This folder holds the given tests, the reference program and our F1 program.

| Path | What it is | Source |
|---|---|---|
| `asm/`, `tests/`, `doit.sh`, `assemble.sh`, `verification.md` | Given verification tests and the script that runs them | Given (unchanged) |
| `reference/` | Reference PDF program `pdf.s` and its input data (`gaussian`, `noisy`, `triangle`) | Given (unchanged) |
| `f1/f1.S` | Our F1 starting-lights program | Team 7 |

## Given tests

Run with `make verify` from the repo root. It runs `doit.sh` unchanged and fails if any test
fails. All five pass on this CPU.

| Test | Expected `a0` |
|---|---|
| `1_addi_bne` | 254 |
| `2_li_add` | 1000 |
| `3_lbu_sb` | 300 |
| `4_jal_ret` | 53 |
| `5_pdf` | 15363 |

## Reference program (PDF)

Run with `make pdf DIST=<gaussian|noisy|triangle>`.

## F1 starting lights

Run with `make f1` (`F1_HZ` sets the simulated clock, default 830 Hz).
