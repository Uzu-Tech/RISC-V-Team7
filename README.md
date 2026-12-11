# Post-quantum extension

I extended the team’s pipelined RISC-V CPU with RV32M arithmetic and custom
instructions for ML-KEM-512. The benchmark in
[verification/pqc/mlkem](verification/pqc/mlkem) runs key generation,
encapsulation and decapsulation with deterministic inputs, then checks that
both sides derived the same 32-byte shared secret.

## What I achieved

- [RV32M multiplication](rtl/multiply.sv) and [division](rtl/divide.sv).
  The multiplier supports low- and high-word products. The iterative divider
  supports signed and unsigned quotient and remainder instructions and stalls
  the pipeline until the result is ready.
- [`MODMULQ`](rtl/modq.sv) multiplies two signed 16-bit coefficients and
  applies Montgomery reduction modulo 3329. The benchmark first uses it in
  the polynomial products for matrix-vector multiplication, then in the
  forward and inverse number-theoretic transforms (NTTs).
- The [Keccak unit](rtl/keccak.sv) accelerates the permutation underlying
  SHA-3 and SHAKE. The benchmarked interface loads and reads back all 50
  words of state for each permutation and issues one instruction per round.
  The separate `mlkem_keccak` build keeps the sponge state in hardware
  across the rounds and issues one `KPERM` instruction for all 24 rounds.
- The PQC runtime loads separate instruction and data images so ML-KEM can
  use constant tables and initialised variables in the simulator.

## Where to find my work

| What | Where |
|---|---|
| ML-KEM-512 exchange and hardware wrappers | [verification/pqc/mlkem](verification/pqc/mlkem) |
| Standalone verification | [Verification](#verification) |
| Saved cycle counts and benchmark reports | [Performance](#performance) |
| Design decisions and contribution history | [My personal statement on main](https://github.com/Uzu-Tech/RISC-V-Team7/blob/main/statements/IVAN_CONTRIBUTIONS.md) |

## Building and running

From the repository root, with CMake 3.20+, Verilator 5, GoogleTest, a native
C++ compiler and a bare-metal RISC-V GCC toolchain installed, run the targets below. The simulator runs locally without a Vbuddy.

| Command | What it does |
|---|---|
| `make pqc-test` | Build and run the standalone extension tests. |
| `make pqc` | Run both benchmark series. |
| `make pqc-rv32im` | Run RV32IM and write `build/pqc-rv32im/results.md`. |
| `make pqc-rv32i` | Run RV32I and write `build/pqc-rv32i/results.md`. |

Use `BUILD=path` to choose a different build root. The default is `build/`.

## Verification

Run `make pqc-test` to build and run all 17 standalone module tests.
CTest prints the test names and reports any failures.

| Test source | Tests | Coverage |
|---|---:|---|
| [Keccak](verification/tests/keccak/keccak.cpp) | 6 | Checks all 25 lanes against reference vectors, both halves of each lane, invalid commands and indices, permutation stall timing, reset mid-permutation, and absorb and clear. |
| [Modular multiplication](verification/tests/modq/modq.cpp) | 4 | Checks an NTT twiddle factor, boundary and full-width coefficients, and random products against the PQClean C reference. |
| [Multiplier](verification/tests/multiply/multiply.cpp) | 2 | Checks low- and high-word products for signed and unsigned operands using boundary and random inputs. |
| [Divider](verification/tests/divide/divide.cpp) | 5 | Checks signed and unsigned quotients and remainders, overflow, division by zero, requests while busy, and reset. |

Run `make check` for the full repository test suite and the supplied verification tests.

## Performance

These are simulated CPU cycles for a full ML-KEM-512 exchange, measured from
reset to `_halt`. Each row adds to the preceding configuration. The RV32IM
baseline already uses the standard hardware multiplier. The RV32I baseline
uses software multiplication.

| ML-KEM configuration | RV32IM cycles | RV32I cycles |
|---|---:|---:|
| Baseline | 3,775,225 | 9,299,418 |
| Add `MODMULQ` to polynomial products | 3,556,345 | 6,976,182 |
| Extend `MODMULQ` to both NTTs | 3,277,819 | 3,687,748 |
| Add hardware Keccak, one instruction per round | 1,306,004 | 1,715,933 |
| Add hardware multiply in compression and Barrett reduction | — | 1,334,237 |

The saved reports include retired instructions, CPI, branch prediction and
load-use stalls. [RV32IM report](bench/mlkem_rv32im_results.md) · [RV32I report](bench/mlkem_results.md)

The runner also prints the tables in the terminal. Look for the `ml-kem` rows.
A successful exchange shows `a0 = 0xB6909F9C` and status `ok`. The `+keccak`
row runs `mlkem_keccak_rounds`. The runner builds `mlkem_keccak` alongside it,
and the full-permutation instruction has separate verification coverage.

## Repository layout

| Path | Extension contents |
|---|---|
| [rtl/](rtl) | RV32M arithmetic, modular multiplication, Keccak, and pipeline wiring. |
| [verification/pqc/](verification/pqc) | ML-KEM-512 and the `fib_table` data-loading test program. |
| [verification/runtime/](verification/runtime) | PQC startup code and linker script for separate instruction and data images. |
| [verification/tests/](verification/tests) | Standalone module tests and CPU integration tests. |
| [bench/](bench) | Simulator benchmark runner and saved reports. |

Generated programs are under `build/pqc-<architecture>/programs/<name>/`.
Use `<name>.dis` to inspect the compiled code and `<name>_data.hex` to
inspect the constant and initialised data image.
