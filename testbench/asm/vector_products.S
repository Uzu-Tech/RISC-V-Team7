    .text
    .globl _start
_start:
    lw   t0, 0(zero)           # Mode: 0 = GPROD2, 1 = prepacked MATVEC2, 2 = pack then MATVEC2
    lw   t1, 4(zero)           # Number of input pairs
    li   s0, 0x100             # Two input words per pair
    li   s1, 0x200             # One output word per pair
    slli t1, t1, 3
    add  s2, s0, t1            # End of inputs
    beqz t0, geometric_loop
    li   t1, 1
    beq  t0, t1, matrix_loop
    j    pack_matrix_loop

    .macro geometric_product
        .insn r 0x0b, 0, 0, a0, a0, a1
    .endm

    .macro matrix_product
        .insn r 0x0b, 1, 0, a0, a0, a1
    .endm

    .macro pack_and_multiply
        # Extend the packed vector [x, y, 0, 0] to the matrix [x, y, -y, x].
        srli t0, a0, 8
        neg  t0, t0
        andi t0, t0, 0xff
        slli t0, t0, 16        # -y in byte 2
        slli t1, a0, 24        #  x in byte 3
        or   t0, t0, t1
        or   a0, a0, t0
        matrix_product
    .endm

    .macro product_loop name, kernel
\name\()_loop:
        lw   a0, 0(s0)
        lw   a1, 4(s0)
        \kernel
        sw   a0, 0(s1)
        addi s0, s0, 8
        addi s1, s1, 4
        bne  s0, s2, \name\()_loop
\name\()_end:
        j    _halt
    .endm

    product_loop geometric, geometric_product
    product_loop matrix, matrix_product
    product_loop pack_matrix, pack_and_multiply
