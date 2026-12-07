// Benchmark: add two 16x16 integer matrices.
// Nested loops with predictable loop branches, and loads feeding an add straight away.
// Returns a checksum of the result matrix.

#define N 16

static __attribute__((noinline)) void matrix_add(int a[N][N], int b[N][N], int c[N][N])
{
    for (int i = 0; i < N; ++i)
        for (int j = 0; j < N; ++j)
            c[i][j] = a[i][j] + b[i][j];
}

int main(void)
{
    int a[N][N], b[N][N], c[N][N];
    for (int i = 0; i < N; ++i) {
        for (int j = 0; j < N; ++j) {
            a[i][j] = ((i + 2 * j) & 15) - 7;
            b[i][j] = (i << 4) ^ j;
        }
    }

    matrix_add(a, b, c);

    unsigned checksum = 0;
    for (int i = 0; i < N; ++i)
        for (int j = 0; j < N; ++j)
            checksum = ((checksum << 5) | (checksum >> 27)) ^ (unsigned)c[i][j];
    return (int)checksum;
}
