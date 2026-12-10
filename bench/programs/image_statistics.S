.text
.globl _start
_start:
    li s0, 0x10000
    lw s1, -4(s0)       # log2(pixel count), supplied with the image
    li t0, 1
    sll t0, t0, s1
    add s2, s0, t0
    mv t0, s0
    li a1, 255
minimum:
    lbu t1, 0(t0)
    bgeu t1, a1, advance
    mv a1, t1
advance:
    addi t0, t0, 1
    bne t0, s2, minimum
    mv t0, s0
    li a2, 0
sum:
    lbu t1, 0(t0)
    add a2, a2, t1
    addi t0, t0, 1
    bne t0, s2, sum
    srl a2, a2, s1
    mv t0, s0
    li a0, 0
above_mean:
    lbu t1, 0(t0)
    sltu t2, a2, t1
    add a0, a0, t2
    addi t0, t0, 1
    bne t0, s2, above_mean
    j _halt
