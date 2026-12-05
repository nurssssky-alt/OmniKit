#include <stdio.h>

int omnikit_probe_value(void);

int main(void) {
    int value = omnikit_probe_value();
    printf("insert-image probe: %d\n", value);
    return value == 73 ? 0 : 1;
}
