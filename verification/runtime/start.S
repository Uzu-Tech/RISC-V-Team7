# verification/runtime/start.S
    .text
    .globl _start
_start:
    li  sp, 0x20000  # Stack grows down from the end of 128 KiB data memory
    jal ra, main
    j   _halt
