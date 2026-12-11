# Pipelined RV32I CPU

This branch holds our first pipelined CPU: the single-cycle CPU split into five stages (Fetch,
Decode, Execute, Memory, Write Back). It passes the given tests. The final CPU, with a
restructured pipeline and every extension, is on
[main](https://github.com/Uzu-Tech/RISC-V-Team7/tree/main).

## What this branch adds

- **Pipeline registers** between the stages: `if_id.sv`, `id_ex.sv`, `ex_mem.sv` and `mem_wb.sv`.
- **Forwarding** (`forwarding_unit.sv`): Execute takes a result from Memory or Write Back instead
  of waiting for it to reach the register file.
- **Hazard handling** (`hazard_unit.sv`): an instruction that uses the result of the load just
  before it stalls for one cycle, and a taken branch or jump flushes the two instructions fetched
  after it.
- **Performance counters** (`perf_counter.sv`), which the pipeline tests use to check stalls and
  flushes.

## Running it

```sh
make deps                  # install dependencies with apt-get or Homebrew
make                       # build the CPU and run our tests
make verify                # run the given tests with the given tb/doit.sh
make f1                    # run our F1 program on the Vbuddy
make pdf DIST=gaussian     # run the reference pdf program on the Vbuddy (gaussian, noisy or triangle)
```

Our tests are in `verification/tests/`: unit tests for the forwarding and hazard units, and whole
programs on the CPU in `top/`. For the Vbuddy commands, copy `vbuddy.cfg.example` to `vbuddy.cfg`
and put your serial port on its first line.
