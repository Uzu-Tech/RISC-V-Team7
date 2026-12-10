
const unsigned first_terms[4] = {0, 1, 1, 2};
unsigned count = 20;
unsigned terms[32];

int main(void)
{
    // count is a non-const global, so the compiler can't unroll this and must really
    // load first_terms from data memory.
    for (unsigned i = 0; i < count; ++i) {
        terms[i] = i < 4 ? first_terms[i] : terms[i - 1] + terms[i - 2];
    }
    return terms[count - 1];
}
