#include <stdio.h>
int f(int x) { return x > 3 ? x * 2 : x + 1; }
int main(void) { int s = 0; for (int i = 0; i < 100; i++) s += f(i); printf("%d\n", s); return 0; }
