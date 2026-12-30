static int calls = 0;

static int increment(void) {
    calls += 1;
    return calls;
}

int object_c(int x) {
    return x + increment();
}
