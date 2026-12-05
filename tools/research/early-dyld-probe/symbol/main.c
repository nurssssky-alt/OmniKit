#include <stdio.h>
int omnikit_new(void);
int main(void) { int n = omnikit_new(); printf("symbol probe: %d\n", n); return n == 73 ? 0 : 1; }
