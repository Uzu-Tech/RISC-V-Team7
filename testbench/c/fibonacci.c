#define N 10

int main(void) {
    int dp1 = 1;
    int dp2 = 0;

    if (N <= 1) return N;

    int sum = 1;

    for (int i = 2; i < N; i++) {
        int tmp = dp1;
        dp1 += dp2;
        dp2 = tmp;
        sum += dp1;
    }
    
    return sum;
}