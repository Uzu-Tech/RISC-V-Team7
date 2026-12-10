/* Linker script for large C programs (ML-KEM) on our Harvard RISC-V CPU.
 *
 * The CPU fetches instructions only from instruction memory and loads/stores
 * only reach data memory, so constant tables (.rodata) and variables must live
 * in data memory, not next to the code.
 *
 *   IMEM 0xBFC00000 - 0xBFC0FFFF (64 KiB)  .text
 *   DMEM 0x00010000 - 0x0001FFFF (64 KiB)  .rodata, .data, .bss, then the stack
 *                                            growing down from 0x00020000
 *
 * DMEM starts at 0x10000 because data_mem.sv loads its hex file at
 * DATA_LOAD_BASE (0x10000), so the data image lands in place with no RTL change.
 * If a program outgrows either region the link fails instead of silently
 * producing a truncated image.
 */
OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    IMEM (rx) : ORIGIN = 0xBFC00000, LENGTH = 64K
    DMEM (rw) : ORIGIN = 0x00010000, LENGTH = 64K
}

SECTIONS
{
    .text : {
        *(.text.start)                  /* _start first: the CPU resets to 0xBFC00000 */
        *(.text .text.*)
    } > IMEM

    .rodata : {
        *(.rodata .rodata.* .srodata .srodata.*)
    } > DMEM

    .data : {
        *(.data .data.* .sdata .sdata.*)
    } > DMEM

    .bss (NOLOAD) : {
        . = ALIGN(4);
        __bss_start = .;
        *(.bss .bss.* .sbss .sbss.* COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > DMEM

    __stack_top = ORIGIN(DMEM) + LENGTH(DMEM);     /* 0x00020000 */

    /DISCARD/ : { *(.eh_frame*) *(.comment) }
}
