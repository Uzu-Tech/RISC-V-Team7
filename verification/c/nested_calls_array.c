static __attribute__((noinline)) int transform(int value)
{
    return value + value + 1;
}

static __attribute__((noinline)) int transform_and_sum(int *values, unsigned count)
{
    int sum = 0;
    for (unsigned i = 0; i < count; ++i) {
        int transformed = transform(values[i]);
        values[i] = transformed;
        sum += transformed;
    }
    return sum;
}

int main(void)
{
    int values[4];
    values[0] = 3;
    values[1] = -2;
    values[2] = 7;
    values[3] = 0;

    int sum = transform_and_sum(values, 4);
    if (values[0] != 7 || values[1] != -3 || values[2] != 15 || values[3] != 1) {
        return -1;
    }
    return sum;
}
