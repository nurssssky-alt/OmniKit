#include <stdio.h>
extern const unsigned long omnikit_data;
int omnikit_legacy(void);
int main(void) {
    unsigned long value = omnikit_data;
    int legacy = omnikit_legacy();
    printf("data: %lu legacy: %d\n", value, legacy);
    return value == 73 && legacy == 1 ? 0 : 1;
}
