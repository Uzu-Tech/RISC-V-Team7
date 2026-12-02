# testbench/runtime/start.S
    .text
    .globl _start
_start:
    li  sp, 0x0  # Data memory starts at 0x0
    jal ra, main
    j   _halt