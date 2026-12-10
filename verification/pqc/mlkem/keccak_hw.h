// RV32 custom-1 instructions used by the SHA-3 and SHAKE hardware path.
#ifndef KECCAK_HW_H
#define KECCAK_HW_H

#include <stddef.h>
#include <stdint.h>

static inline void kperm(void) {
    __asm__ volatile(".insn r 0x2b, 5, 0, zero, zero, zero" ::: "memory");
}

static inline void kxor(unsigned word, uint32_t value) {
    __asm__ volatile(".insn r 0x2b, 3, 0, zero, %0, %1" :: "r"(word), "r"(value) : "memory");
}

static inline uint32_t krd(unsigned word) {
    uint32_t value;
    __asm__ volatile(".insn r 0x2b, 1, 0, %0, %1, zero" : "=r"(value) : "r"(word) : "memory");
    return value;
}

// Public API contexts keep their own copy between calls, so callers can interleave hashes.
static void keccak_hw_load(const uint64_t state[25]) {
#pragma GCC unroll 8
    for (unsigned i = 0; i < 25; i++) {
        uint64_t lane = state[i];
        __asm__ volatile(".insn r 0x2b, 0, 0, zero, %0, %1" ::
                         "r"(2*i), "r"((uint32_t)lane) : "memory");
        __asm__ volatile(".insn r 0x2b, 0, 0, zero, %0, %1" ::
                         "r"(2*i + 1), "r"((uint32_t)(lane >> 32)) : "memory");
    }
}

static void keccak_hw_save(uint64_t state[25]) {
#pragma GCC unroll 8
    for (unsigned i = 0; i < 25; i++) {
        uint32_t low = krd(2*i);
        uint32_t high = krd(2*i + 1);
        state[i] = (uint64_t)high << 32 | low;
    }
}

// data_mem supports unaligned LW and SW. Only transfer complete words this way.
static void keccak_hw_xor_bytes(const uint8_t *input, unsigned len, unsigned offset) {
    while (len && (offset % 4)) {
        kxor(offset / 4, (uint32_t)*input++ << (8 * (offset % 4)));
        offset++;
        len--;
    }
    unsigned word = offset / 4;
#pragma GCC unroll 8
    while (len >= 4) {
        uint32_t value;
        __asm__ ("lw %0, 0(%1)" : "=r"(value) : "r"(input) : "memory");
        kxor(word++, value);
        input += 4;
        len -= 4;
    }
    if (len) {
        uint32_t last = 0;
        for (unsigned i = 0; i < len; i++)
            last |= (uint32_t)input[i] << (8*i);
        kxor(word, last);
    }
}

// offset is the number of bytes already absorbed into the current block.
static unsigned keccak_hw_update(const uint8_t *input, size_t len, unsigned rate, unsigned offset) {
    while (len >= rate - offset) {
        unsigned bytes = rate - offset;
        keccak_hw_xor_bytes(input, bytes, offset);
        kperm();
        input += bytes;
        len -= bytes;
        offset = 0;
    }
    keccak_hw_xor_bytes(input, len, offset);
    return offset + len;
}

static void keccak_hw_absorb(const uint8_t *input, size_t len, unsigned rate, uint8_t suffix) {
    __asm__ volatile(".insn r 0x2b, 4, 0, zero, zero, zero" ::: "memory"); // KCLEAR
    unsigned offset = keccak_hw_update(input, len, rate, 0);
    kxor(offset / 4, (uint32_t)suffix << (8 * (offset % 4)));
    kxor(rate / 4 - 1, 0x80000000u); // final padding bit
}

static unsigned keccak_hw_squeeze(uint8_t *out, size_t len, unsigned rate) {
    unsigned unread = 0;
    while (len > 0) {
        kperm();
        unsigned bytes = len < rate ? len : rate;
        unsigned words = bytes / 4;
#pragma GCC unroll 8
        for (unsigned i = 0; i < words; i++) {
            uint32_t value = krd(i);
            __asm__ volatile("sw %0, 0(%1)" :: "r"(value), "r"(out + 4*i) : "memory");
        }
        if (bytes % 4) {
            uint32_t last = krd(words);
            for (unsigned i = 0; i < bytes % 4; i++)
                out[4*words + i] = (uint8_t)(last >> (8*i));
        }
        unread = rate - bytes;
        out += bytes;
        len -= bytes;
    }
    return unread;
}

#endif
