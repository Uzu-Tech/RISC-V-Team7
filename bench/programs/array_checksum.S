.text
.globl _start
_start:
    li t0, 0x10000
    li t1, 1024
    li a0, 0
sum_word:
    lw t2, 0(t0)
    add a0, a0, t2
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, sum_word
    j _halt
