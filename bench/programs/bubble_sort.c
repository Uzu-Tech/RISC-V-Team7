// Benchmark: bubble sort of 64 pseudo-random values.
// Branch heavy (the swap branch depends on the data, so it is hard to predict) with many
// loads whose results are compared straight away (load-use stalls).
// Returns a checksum of the sorted array, or -1 if it is not sorted.
// rv32i has no multiply and the programs are linked without libgcc, so only shifts and xor are used.

#define N 64

static __attribute__((noinline)) void bubble_sort(int *values, int count)
{
    for (int end = count - 1; end > 0; --end) {
        for (int i = 0; i < end; ++i) {
            if (values[i] > values[i + 1]) {
                int tmp = values[i];
                values[i] = values[i + 1];
                values[i + 1] = tmp;
            }
        }
    }
}

int main(void)
{
    int values[N];
    unsigned x = 2463534242u;  // xorshift32 seed
    for (int i = 0; i < N; ++i) {
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        values[i] = (int)(x & 0xFFFF);
    }

    bubble_sort(values, N);

    unsigned checksum = 0;
    for (int i = 0; i < N; ++i) {
        if (i > 0 && values[i - 1] > values[i]) return -1;
        checksum = ((checksum << 5) | (checksum >> 27)) ^ (unsigned)values[i];
    }
    return (int)checksum;
}
