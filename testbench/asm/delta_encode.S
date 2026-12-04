    .text
    .globl main
main:
    # Four signed byte samples in little-endian order: 5, 1, -128, 0.
    li   s0, 0x100
    li   t0, 0x00800105
    sw   t0, 0(s0)
    lw   s1, 0(s0)
    li   s2, 0       # previous sample
    li   s3, 0       # bit offset within the packed word
    li   s4, 0       # packed low bytes of the deltas
    li   s5, 0       # largest absolute delta
    li   s6, 255     # byte mask
    li   s7, 31      # shift to broadcast a sign bit
    addi s8, s0, 4   # one status byte per sample

.Lsample:
    srl  t0, s1, s3
    slli t0, t0, 24
    srai t0, t0, 24  # unpack signed sample
    sub  t1, t0, s2
    and  t2, t1, s6
    sll  t2, t2, s3
    or   s4, s4, t2

    sra  t2, t1, s7
    xor  t3, t1, t2
    sub  t3, t3, t2  # absolute delta
    sltu t4, s5, t3
    beq  t4, zero, .Lstatus
    mv   s5, t3

.Lstatus:
    # Bits 0..2 record a falling sample, a delta outside [-128,127],
    # and a negative sample, respectively.
    addi  t2, t1, 128
    sltiu t2, t2, 256
    xori  t2, t2, 1
    slli  t2, t2, 1
    slt   t3, t0, s2
    or    t2, t2, t3
    slti  t3, t0, 0
    beq   t3, zero, .Lstore
    ori   t2, t2, 4
.Lstore:
    sb   t2, 0(s8)
    mv   s2, t0
    addi s8, s8, 1
    addi s3, s3, 8
    li   t2, 32
    bne  s3, t2, .Lsample

    sw   s4, 0(s0)
    lw   a0, 0(s0)
    lw   a1, 4(s0)
    mv   a2, s5
