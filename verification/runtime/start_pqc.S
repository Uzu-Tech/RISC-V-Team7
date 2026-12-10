# verification/runtime/start_pqc.S
# Startup for programs linked with pqc.ld. Placed in .text.start so the linker
# puts it at 0xBFC00000, where the CPU begins after reset.
    .section .text.start
    .globl _start
_start:
    la   sp, __stack_top        # Stack grows down from the top of data memory (0x20000)

    # C requires globals without an initial value (.bss) to start at zero.
    la   t0, __bss_start
    la   t1, __bss_end
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b

2:  call main
    j    _halt                  # halt.S: an infinite loop the testbench treats as "finished"
