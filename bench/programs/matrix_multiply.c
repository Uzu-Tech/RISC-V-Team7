// Benchmark: 8x8 integer matrix multiply, C = A * B.
// Triple nested loops; rv32i has no MUL, so each * is a call to libgcc's __mulsi3.
// With A[i][k] = i + k and B[k][j] = k + j, C[7][7] = sum over k of (7 + k)^2 = 924, which is returned.

#define N 8

int main(void)
{
    int a[N][N], b[N][N], c[N][N];
    for (int i = 0; i < N; ++i) {
        for (int j = 0; j < N; ++j) {
            a[i][j] = i + j;
            b[i][j] = i + j;
        }
    }

    for (int i = 0; i < N; ++i) {
        for (int j = 0; j < N; ++j) {
            int sum = 0;
            for (int k = 0; k < N; ++k) sum += a[i][k] * b[k][j];
            c[i][j] = sum;
        }
    }
    return c[N - 1][N - 1];
}
