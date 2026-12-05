#include <errno.h>
#include <stdint.h>
#include <stdio.h>

extern int32_t swift_errno_value(void) __asm__("_$s6Darwin5errnos5Int32Vvg");

int main(void) {
    errno = EDOM;
    int32_t value = swift_errno_value();
    if (value != EDOM) {
        fprintf(stderr, "FAIL: Swift errno getter returned %d, expected %d\n", value, EDOM);
        return 1;
    }
    puts("PASS: Swift errno getter called through the re-export");
    return 0;
}
