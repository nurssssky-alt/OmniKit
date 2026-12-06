#include <stdio.h>
int metadata_probe_main(void);
int omnikit_probe_value(void);
int main(void) {
    if (omnikit_probe_value() != 73 || metadata_probe_main() != 0) return 1;
    puts("PASS: missing framework and redirected metadata coexist");
    return 0;
}
