#include <stdio.h>
int omnikit_new(void);
int omnikit_legacy(void);
int main(void) {
    int newer = omnikit_new(), old = omnikit_legacy();
    printf("wrapper probe: %d %d\n", newer, old);
    return newer == 73 && old == 1 ? 0 : 1;
}
