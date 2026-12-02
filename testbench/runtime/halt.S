    .text
    .globl _halt
_halt:
    li   t6, 1
1:  bne  t6, zero, 1b