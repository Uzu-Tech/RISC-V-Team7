// Benchmark: branches with simple patterns and biases. A dynamic predictor can learn each of
// them, but a static one (always or never taken, BTFN) cannot. Bit masks rather than % keep
// libgcc's division routine (and its own branches) out of the measurement.
// Returns 2563 when correct: 63 * 1 + 250 * 2 + 500 * 3 + 125 * 4.

#define N 1000

int main(void)
{
    int count = 0;
    for (int i = 0; i < N; ++i) {
        if ((i & 15) == 0) count += 1;            // biased: true 1 time in 16
        if ((i & 3) == 0) count += 2;             // repeating: true, false, false, false
        if (i & 1) count += 3;                    // alternating: false, true
        if ((i & 3) == 0 && (i & 4)) count += 4;  // depends on the branch above
    }
    return count;
}
