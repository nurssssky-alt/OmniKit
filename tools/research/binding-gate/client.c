// OmniLink client: calls a newer SwiftCore entry point that iOS 16 lacks and
// compares it with the older function that iOS 16 does provide. This file is
// compiled once; the variants differ only in which provider the link step
// records for `swift_getTypeByMangledNameInContext2`.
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
        const void *older = swift_getTypeByMangledNameInContext(name, strlen(name), NULL, NULL);
        const void *newer = swift_getTypeByMangledNameInContext2(name, strlen(name), NULL, NULL);
        if (older != newer) return 2 + (int)i;
    }
    puts("PASS: newer and older context lookups agree");
    return 0;
}
