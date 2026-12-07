// Benchmark: bubble sort of the numbers 0..63 in a shuffled order.
// Branch heavy (whether to swap depends on the data) with loads compared straight away
// (load-use stalls). Returns how many values end up in their sorted place: 64 when correct.

#define N 64

static void bubble_sort(int *values, int count)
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
    for (int i = 0; i < N; ++i) values[i] = (i * 37) % N;  // 37 is odd, so this shuffles 0..63

    bubble_sort(values, N);

    int in_place = 0;
    for (int i = 0; i < N; ++i) in_place += values[i] == i;
    return in_place;
}
