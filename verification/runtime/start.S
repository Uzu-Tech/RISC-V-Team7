# verification/runtime/start.S
    .text
    .globl _start
_start:
    li  sp, 0x20000  # Start of stack memory
    jal ra, main
    j   _halt
