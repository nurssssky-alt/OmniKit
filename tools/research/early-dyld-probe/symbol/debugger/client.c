#include <stdio.h>
int omnikit_new(void);
int omnikit_legacy(void);
int main(void) {
    int n = omnikit_new(), legacy = omnikit_legacy();
    printf("new: %d legacy: %d\n", n, legacy);
    return (n == 73 || n == 19) && legacy == 1 ? 0 : 1;
}
