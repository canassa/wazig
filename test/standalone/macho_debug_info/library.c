static int calls = 0;

int library_c(int x) {
    calls += 1;
    return x + calls;
}
