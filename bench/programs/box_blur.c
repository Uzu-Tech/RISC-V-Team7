// Benchmark: 3x3 box blur of an 8x8 grid. Each cell becomes the sum of itself and its
// neighbours that are inside the grid. Nested loops like a matrix multiply, but only adds, so
// no calls to libgcc's __mulsi3 and every branch measured is this program's own:
//   - loops: inner loops of 3 and outer loops of 8, each exiting once per pass
//   - the bounds check: passes almost always, fails only at the grid's edges (biased)
// Returns the sum of all blurred cells: 3388 when correct.

#define N 8

int main(void)
{
    int in[N][N], out[N][N];
    for (int y = 0; y < N; ++y)
        for (int x = 0; x < N; ++x)
            in[y][x] = y + x;

    for (int y = 0; y < N; ++y) {
        for (int x = 0; x < N; ++x) {
            int sum = 0;
            for (int dy = -1; dy <= 1; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    int ny = y + dy, nx = x + dx;
                    if (ny >= 0 && ny < N && nx >= 0 && nx < N) sum += in[ny][nx];
                }
            }
            out[y][x] = sum;
        }
    }

    int total = 0;
    for (int y = 0; y < N; ++y)
        for (int x = 0; x < N; ++x)
            total += out[y][x];
    return total;
}
