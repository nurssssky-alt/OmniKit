#include <errno.h>
#include <stdint.h>
#include <stdio.h>
extern int metadata_probe_main(void);
extern int omnikit_probe_value(void);
extern int32_t omnikit_observation_test(void);
extern int32_t omnikit_synchronization_test(void);
extern int32_t swift_errno_value(void) __asm__("_$s6Darwin5errnos5Int32Vvg");
int main(void) {
    fputs("stage:main\n", stderr);
    errno = EDOM;
    if (omnikit_probe_value() != 73 || swift_errno_value() != EDOM || metadata_probe_main() != 0) return 1;
    fputs("stage:before-observation\n", stderr);
    if (omnikit_observation_test() != 1) return 1;
    fputs("stage:before-mutex\n", stderr);
    if (omnikit_synchronization_test() != 1) return 1;
    fputs("stage:after-mutex\n", stderr);
    puts("PASS: combined synchronization and observation");
    return 0;
}
