#include <stdint.h>

extern int32_t swift_errno_value(void) __asm__("_$s6Darwin5errnos5Int32Vvg");
volatile int32_t omnikit_carrier_observed_errno;

__attribute__((constructor)) static void carrier_init(void) {
    omnikit_carrier_observed_errno = swift_errno_value();
}
