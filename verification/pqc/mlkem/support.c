// What ML-KEM normally gets from the C library and operating system, which this CPU doesn't have
// (programs are built with -nostdlib).
//
// On a PC, build with -DPQC_HOST to use the real C library instead. Only randombytes is shared,
// so the PC and the CPU use the same "random" bytes and must produce the same keys.

#include <stddef.h>
#include <stdint.h>

#include "randombytes.h"

// Not secure: a fixed-seed xorshift generator, so every run produces the same keys and the result
// can be checked against a PC. Uses only shifts and XORs, so it needs no multiplies on rv32i.
static uint32_t rng_state = 0x2545F491u;

int PQCLEAN_randombytes(uint8_t *out, size_t n)
{
    for (size_t i = 0; i < n; ++i) {
        uint32_t x = rng_state;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        rng_state = x;
        out[i] = (uint8_t)x;
    }
    return 0;
}

#ifndef PQC_HOST

// Byte copy, fill and compare. GCC also calls these itself, e.g. to copy a struct.
void *memcpy(void *dst, const void *src, size_t n)
{
    uint8_t *d = dst;
    const uint8_t *s = src;
    while (n--) *d++ = *s++;
    return dst;
}

void *memset(void *dst, int value, size_t n)
{
    uint8_t *d = dst;
    while (n--) *d++ = (uint8_t)value;
    return dst;
}

int memcmp(const void *a, const void *b, size_t n)
{
    const uint8_t *x = a, *y = b;
    for (; n; --n, ++x, ++y) {
        if (*x != *y) return *x - *y;
    }
    return 0;
}

// fips202.c allocates its Keccak state (at most 26 x 64-bit words) and frees it when done, with
// only a few allocated at once, so a handful of fixed-size slots replaces a real heap.
#define SLOT_BYTES (26 * 8)
#define SLOTS      8

static uint64_t slots[SLOTS][SLOT_BYTES / 8];
static uint8_t slot_used[SLOTS];

void *malloc(size_t n)
{
    if (n > SLOT_BYTES) return NULL;
    for (int i = 0; i < SLOTS; ++i) {
        if (!slot_used[i]) {
            slot_used[i] = 1;
            return slots[i];
        }
    }
    return NULL;
}

void free(void *p)
{
    for (int i = 0; i < SLOTS; ++i) {
        if (p == slots[i]) slot_used[i] = 0;
    }
}

// fips202.c calls exit() if malloc fails. There is no OS to return to, so stop at _halt with
// a0 = 0xFFFFFFFF, which the test reports as a clear failure.
void exit(int status)
{
    (void)status;
    __asm__ volatile("li a0, -1\n\tj _halt");
    __builtin_unreachable();
}

#endif
