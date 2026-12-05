#include <stddef.h>
#include <stdio.h>
#include <string.h>

extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *, size_t, const void *, const void *const *);
extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext2(const char *, size_t, const void *, const void *const *);

int main(void) {
    const char *names[] = {"Si", "SS", "Sb", "SaySiG", "SDySSSiG", "SiSg", "not-a-swift-type"};
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); ++i) {
        const char *name = names[i];
        const void *expected = swift_getTypeByMangledNameInContext(name, strlen(name), NULL, NULL);
        const void *actual = swift_getTypeByMangledNameInContext2(name, strlen(name), NULL, NULL);
        if (expected != actual || (i < 6 && !expected) || (i == 6 && expected)) return 1;
    }
    puts("PASS: primitive, concrete generic, optional and invalid metadata lookups match");
    return 0;
}
