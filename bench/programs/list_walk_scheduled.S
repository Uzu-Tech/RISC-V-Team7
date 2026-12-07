# Benchmark: the same list walk as list_walk.S, with the instructions reordered so no load's
# result is needed by the instruction straight after it. Same instruction count, no load-use stalls.
# Returns a0 = 3968, the same as list_walk.S.

.equ NODES, 32
.equ LAPS, 8
.equ LIST_BASE, 0x1000

.text
.globl main
main:
    li   s0, LIST_BASE
    li   t0, 0
    li   t1, NODES
    mv   t2, s0
build:
    addi t3, t2, 8
    sw   t3, 0(t2)
    sw   t0, 4(t2)
    mv   t2, t3
    addi t0, t0, 1
    bne  t0, t1, build
    sw   s0, -8(t2)

    li   a0, 0
    li   t4, NODES * LAPS
    mv   t2, s0
walk:
    lw   t3, 4(t2)
    lw   t2, 0(t2)
    addi t4, t4, -2
    add  a0, a0, t3         # t3 was loaded two instructions ago
    lw   t5, 4(t2)          # t2 was loaded three instructions ago
    lw   t2, 0(t2)
    add  a0, a0, t5
    bnez t4, walk
    j    _halt
