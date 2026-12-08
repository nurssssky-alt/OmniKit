#include <stddef.h>
#include <stdio.h>
#include <string.h>
extern const void * __attribute__((swiftcall)) swift_getTypeByMangledNameInContext(const char *, size_t, const void *, const void *const *);
extern const void * __attribute__((swiftcall)) swift_getTypeByMangledNameInContext2(const char *, size_t, const void *, const void *const *);
int omnikit_legacy(void);
int main(void) {
    const char *names[] = {"Si", "SS", "Sb", "SaySiG", "SiSg", "not-a-swift-type"};
    for (size_t i = 0; i < sizeof(names)/sizeof(names[0]); ++i) {
        const void *a = swift_getTypeByMangledNameInContext(names[i], strlen(names[i]), NULL, NULL);
        const void *b = swift_getTypeByMangledNameInContext2(names[i], strlen(names[i]), NULL, NULL);
        if (a != b || (i < 5 && !a) || (i == 5 && a)) return 1;
    }
    if (omnikit_legacy() != 1) return 1;
    puts("PASS: metadata and legacy calls");
    return 0;
}
