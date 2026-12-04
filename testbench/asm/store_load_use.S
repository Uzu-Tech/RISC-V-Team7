    .text
    .globl main
main:
    addi t0, zero, 0x100
    addi t1, zero, 42
    addi a0, zero, -1
    addi a1, zero, -1

    # The ALU supplies the address for both memory accesses. The load writes
    # back to a0, which addi must be able to read on the next cycle.
    sw   t1, 0(t0)
    lw   a0, 0(t0)
    addi a1, a0, 1

    # Read the same bytes with signed and unsigned loads.
    li   t1, 0x80ff7f01
    sw   t1, 4(t0)
    lb   a2, 6(t0)
    lbu  a3, 6(t0)
    lh   a4, 6(t0)
    lhu  a5, 6(t0)

    # Change one byte, then two bytes, and read back the whole word each time.
    addi t0, t0, 8
    addi t1, zero, 0xaa
    sb   t1, -3(t0)
    lw   a6, -4(t0)
    li   t1, 0x1234
    sh   t1, -2(t0)
    lw   a7, -4(t0)

    # The original word at 0x100 must survive a write to 0x10100.
    li   t2, 0x10100
    li   t1, 99
    sw   t1, 0(t2)
    lw   s0, -8(t0)
    lw   s1, 0(t2)
