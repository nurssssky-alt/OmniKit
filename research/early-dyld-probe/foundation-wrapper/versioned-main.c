#include <stdio.h>
int omnikit_foundation_probe(void);
int main(void) {
    int value = omnikit_foundation_probe();
    printf("versioned probe: %d\n", value);
    return value == 73 ? 0 : 1;
}
