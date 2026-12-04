.text
.globl main

main:
    addi    t1, zero, 255      # t1 = 255
    addi    a0, zero, 0      # output = 0

mloop:
    addi    a1, zero, 0      # i = 0

iloop:
    addi    a0, a1, 0           # output = i
    addi    a1, a1, 1           # i++
    bne     a1, t1, iloop       # if i != 255, goto iloop
