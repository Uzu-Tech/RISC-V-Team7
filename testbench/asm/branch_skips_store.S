    .text
    .globl main
main:
    # Find the indices of the signed and unsigned extrema among nonzero bytes.
    # Keep the first occurrence of each minimum and the last of each maximum.
    li   t0, 0x100
    li   t1, 0xff04fd03      #  3, -3,  4, -1
    sw   t1, 0(t0)
    li   t1, 0x01fd0400      #  0,  4, -3,  1
    sw   t1, 4(t0)
    li   t1, 0x0002ff01      #  1, -1,  2,  0
    sw   t1, 8(t0)

    lb   s0, 0(t0)          # signed minimum
    mv   s1, s0             # signed maximum
    mv   s2, s0             # unsigned minimum
    mv   s3, s0             # unsigned maximum
    sw   zero, 12(t0)       # all four winning indices initially point to byte 0
    li   t1, 1
    li   t2, 12
.Lscan:
    add  t3, t0, t1
    lb   t4, 0(t3)
    beq  t4, zero, .Lnext

    bge  t4, s0, .Lsigned_max
    mv   s0, t4
    sb   t1, 12(t0)
.Lsigned_max:
    blt  t4, s1, .Lunsigned_min
    mv   s1, t4
    sb   t1, 13(t0)
.Lunsigned_min:
    # A sign-extended byte with bit 7 set also compares above 0..127 unsigned.
    bgeu t4, s2, .Lunsigned_max
    mv   s2, t4
    sb   t1, 14(t0)
.Lunsigned_max:
    bltu t4, s3, .Lnext
    mv   s3, t4
    sb   t1, 15(t0)
.Lnext:
    addi t1, t1, 1
    bne  t1, t2, .Lscan

    lbu  a0, 12(t0)
    lbu  a1, 13(t0)
    lbu  a2, 14(t0)
    lbu  a3, 15(t0)
