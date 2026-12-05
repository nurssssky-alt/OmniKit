#include <errno.h>
#include <stdint.h>
#include <stdio.h>

int omnikit_probe_value(void);
extern int32_t swift_errno_value(void) __asm__("_$s6Darwin5errnos5Int32Vvg");

int main(void) {
    errno = EDOM;
    int32_t value = swift_errno_value();
    if (omnikit_probe_value() != 73 || value != EDOM) {
        fprintf(stderr, "FAIL: shim calls returned unexpected values\n");
        return 1;
    }
    puts("PASS: Symbols marker and Swift errno imports both resolved");
    return 0;
}
