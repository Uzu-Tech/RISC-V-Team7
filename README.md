# Exception handling

This branch adds exception detection to the pipelined CPU. An instruction that causes an
exception is skipped: it doesn't write its destination register, and the CPU records the cause in
`mcause`, which `csrr rd, mcause` reads.

| Exception | `mcause` |
|---|---|
| Illegal instruction: an encoding the CPU doesn't support | 2 |
| Signed overflow in `add`, `addi` or `sub` | 24 (a custom cause) |

[main](https://github.com/Uzu-Tech/RISC-V-Team7/tree/main) keeps the illegal instruction
exception but leaves out the overflow exception, because RV32I arithmetic wraps on overflow.

## Running it

```sh
make test-exceptions       # run the exception testbench
make                       # build the CPU and run our tests
make verify                # run the given tests with the given tb/doit.sh
```

`make test-exceptions` runs `verification/exception_tb.sv`. It tries an illegal instruction, an
overflowing `add`, `addi` and `sub`, an `add` at the signed limit that doesn't overflow, and an
unsupported `div`. For each one it checks `mcause`, whether the destination register was written,
and that the next instruction still runs.

## Files

- `rtl/exception_unit.sv`: skips the faulting instruction and records `mcause`.
- `rtl/control_unit.sv`: flags encodings the CPU doesn't support.
- `rtl/execute.sv`: detects signed overflow.
