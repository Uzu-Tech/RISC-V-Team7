    .text
    .globl __muldi3
    .type __muldi3, @function
__muldi3:
    # a1:a0 and a3:a2 hold the two inputs. Return their low 64 product bits in a1:a0.
    # The high word is the high half of the low-word product plus the two cross-products.
    .insn r 0x33, 3, 1, t0, a0, a2   # mulhu t0, a0, a2
    .insn r 0x33, 0, 1, t1, a1, a2   # mul   t1, a1, a2
    .insn r 0x33, 0, 1, t2, a0, a3   # mul   t2, a0, a3
    .insn r 0x33, 0, 1, a0, a0, a2   # mul   a0, a0, a2
    add a1, t0, t1
    add a1, a1, t2
    ret
    .size __muldi3, .-__muldi3
