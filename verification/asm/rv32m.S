    .text
    .option norelax
    .option arch, +m
    .globl main
main:
    li    t0, -7
    li    t1, 2
    li    t2, -2
    li    t3, 0x80000000
    li    t4, -1
    li    t5, 7

    # Multiplies
    mul    a0, t5, t0       # 7 * -7 = -49
    mulh   a1, t3, t3       # (-2^31)^2 = 2^62: upper word 0x40000000
    mulhsu a2, t4, t4       # -1 * 0xffffffff: upper word 0xffffffff
    mulhu  a3, t4, t4       # 0xffffffff^2: upper word 0xfffffffe

    # Signed divides round towards zero, and the remainder takes the dividend's sign.
    div   a4, t0, t1        # -7 / 2 = -3
    rem   a5, t0, t1        # -7 % 2 = -1
    div   a6, t5, t2        # 7 / -2 = -3
    rem   a7, t5, t2        # 7 % -2 = 1

    # Unsigned
    divu  s0, t0, t1        # 0xfffffff9 / 2 = 0x7ffffffc
    remu  s1, t0, t1        # 1
    divu  s2, t4, t2        # 0xffffffff / 0xfffffffe = 1
    remu  s3, t4, t2        # 1

    # Dividing by zero gives all ones, and the remainder is the dividend.
    div   s4, t5, zero      # -1
    divu  s5, t5, zero      # 0xffffffff
    rem   s6, t0, zero      # -7
    remu  s7, t5, zero      # 7

    # Signed overflow: -2^31 / -1 gives -2^31, remainder 0.
    div   s8, t3, t4        # 0x80000000
    rem   s9, t3, t4        # 0
    divu  s10, t3, t4       # 0x80000000 / 0xffffffff = 0
    remu  s11, t3, t4       # 0x80000000

hazards:
    # Forwarding into a divide, out of it, and between back-to-back divides.
    li    t0, 100
    li    t1, 7
    divu  a0, t0, t1        # 14
    addi  a1, a0, 1         # 15
    remu  a2, t0, t1        # 2
    div   a3, a2, a2        # 1

    # A load straight into a divide, and a quotient stored and loaded back.
    li    t2, 0x200
    li    t3, 1000
    sw    t3, 0(t2)
    lw    t4, 0(t2)
    div   a4, t4, t1        # 1000 / 7 = 142
    sw    a4, 4(t2)
    lw    a5, 4(t2)         # 142

    # Divides while a load that misses in the cache holds the pipeline.
    li    t5, 0x10400
    lw    a6, 0(t5)
    remu  a7, t3, t1        # 1000 % 7 = 6
    lw    a6, 0x400(t5)
    divu  s0, t3, zero      # Done in one cycle, before the load: 0xffffffff
    addi  s1, s0, 2         # 1
    j     _halt
