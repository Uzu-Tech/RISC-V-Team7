# tb: Submission Tests and Evidence

This folder holds what the brief asks to see in `tb/`: the provided tests, the
reference program, our F1 program, and evidence that the single-cycle CPU runs
them.

## Contents

| Path | What it is | Source |
|---|---|---|
| `asm/`, `tests/`, `doit.sh`, `assemble.sh`, `verification.md` | Provided verification tests and the script that runs them | Lecturers (unchanged) |
| `reference/` | Reference PDF program `pdf.s` and its input data (`gaussian`, `noisy`, `triangle`) | Lecturers (unchanged) |
| `f1/f1.S` | Our F1 starting-lights program | Team 7 |
| `results/` | Saved output of the test runs | Team 7 <!-- TODO: add --> |
| <!-- TODO: evidence folders, e.g. `f1/evidence/`, `reference/evidence/` --> | Photos and videos from the Vbuddy | Team 7 |

## Provided tests

Run with `make verify` from the repo root. It runs `doit.sh` unchanged and
fails if any test fails.

| Test | Expected `a0` | Result |
|---|---|---|
| `1_addi_bne` | 254 | <!-- TODO --> |
| `2_li_add` | 1000 | <!-- TODO --> |
| `3_lbu_sb` | 300 | <!-- TODO --> |
| `4_jal_ret` | 53 | <!-- TODO --> |
| `5_pdf` | 15363 | <!-- TODO --> |

<!-- TODO: Link the saved log, e.g. results/verify.log. -->

## Reference program (PDF)

Run with `make pdf DIST=<gaussian|noisy|triangle>`.

<!-- TODO: One image per data file, with the CPU cycles taken to build the PDF
     (printed by make pdf). Say whether pdf.s was modified, and if so what and why. -->

## F1 starting lights

Run with `make f1` (`F1_HZ` sets the simulated clock, default 830 Hz).

<!-- TODO: How the program works in 3-5 lines: subroutine use (JAL, as required by the brief),
     the delay loop, the LFSR random hold, and the trigger choice (starts automatically).
     Then the video link/embed. -->
