.text
.globl _start
_start:
    li t0, 0x10000
    li t1, 4096
    li t2, 0x4000        # 256 zero-initialized word counters
count_pixel:
    lbu t3, 0(t0)
    slli t3, t3, 2
    add t3, t3, t2
    lw t4, 0(t3)
    addi t4, t4, 1
    sw t4, 0(t3)
    addi t0, t0, 1
    addi t1, t1, -1
    bnez t1, count_pixel
    j _halt
