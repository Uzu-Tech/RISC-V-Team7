# Benchmark: walk a circular linked list, summing each node's value.
# Every load is used by the very next instruction, so each one causes a load-use stall.
# Compare with list_walk_scheduled.S, which does the same work with the stalls scheduled away.
# Returns a0 = LAPS * (0 + 1 + ... + NODES-1) = 8 * 496 = 3968.

.equ NODES, 32
.equ LAPS, 8
.equ LIST_BASE, 0x1000    # node i is at LIST_BASE + 8*i: {next, value = i}

.text
.globl main
main:
    li   s0, LIST_BASE
    li   t0, 0
    li   t1, NODES
    mv   t2, s0
build:
    addi t3, t2, 8
    sw   t3, 0(t2)          # next
    sw   t0, 4(t2)          # value
    mv   t2, t3
    addi t0, t0, 1
    bne  t0, t1, build
    sw   s0, -8(t2)         # last node points back to the first

    li   a0, 0
    li   t4, NODES * LAPS
    mv   t2, s0
walk:
    lw   t3, 4(t2)
    add  a0, a0, t3         # uses t3 straight away: stall
    lw   t2, 0(t2)
    lw   t3, 4(t2)          # uses t2 straight away: stall
    add  a0, a0, t3         # stall
    lw   t2, 0(t2)
    addi t4, t4, -2
    bnez t4, walk
    j    _halt
