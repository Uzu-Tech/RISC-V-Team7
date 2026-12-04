    .text
    .globl _halt
_halt:
    li   t6, 1
    .globl _halt_loop
_halt_loop:
    bne  t6, zero, _halt_loop
