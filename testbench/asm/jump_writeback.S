    .text
    .option norelax
    .globl main
main:
    lui   a0, 0x80001
    auipc a1, 0x1
    addi  a7, zero, 0
    jal   a2, subroutine
direct_return:
    addi  a7, a7, 1
    j     _halt

subroutine:
    addi  a7, a7, 2
    lla   t0, indirect_target
    addi  t0, t0, 4
    # The sum is one byte above the aligned target. JALR clears bit zero.
indirect_jump:
    jalr  a3, -3(t0)
indirect_return:
    addi  a7, zero, -1
    j     _halt

indirect_target:
    addi  a7, a7, 4
    jalr  zero, 0(a2)
