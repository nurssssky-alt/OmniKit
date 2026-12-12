#include <stddef.h>
#include <stdio.h>
#include <string.h>
#if defined(OMNIKIT_PACKAGED_METADATA)
#include "packaged-providers.h"
#endif

extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *, size_t, const void *, const void *const *);
extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext2(const char *, size_t, const void *, const void *const *);
extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContextInMetadataState(size_t, const char *, size_t, const void *, const void *const *);
extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContextInMetadataState2(size_t, const char *, size_t, const void *, const void *const *);

int main(void) {
#if defined(OMNIKIT_PACKAGED_METADATA)
    if (!CHECK_RUNTIME_PAIR(swift_getTypeByMangledNameInContext) ||
        !CHECK_RUNTIME_PAIR(swift_getTypeByMangledNameInContextInMetadataState)) return 1;
    puts("PASS: both context lookups keep their native and packaged providers");
#endif
    const char *names[] = {"Si", "SS", "Sb", "SaySiG", "SDySSSiG", "SiSg", "not-a-swift-type"};
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); ++i) {
        const char *name = names[i];
        const void *expected = swift_getTypeByMangledNameInContext(name, strlen(name), NULL, NULL);
        const void *actual = swift_getTypeByMangledNameInContext2(name, strlen(name), NULL, NULL);
        if (expected != actual || (i < 6 && !expected) || (i == 6 && expected)) return 1;
        const size_t states[] = {0, 1, 0x3f, 0xff};
        for (size_t j = 0; j < sizeof(states) / sizeof(states[0]); ++j) {
            const void *oldState = swift_getTypeByMangledNameInContextInMetadataState(states[j], name, strlen(name), NULL, NULL);
            const void *newState = swift_getTypeByMangledNameInContextInMetadataState2(states[j], name, strlen(name), NULL, NULL);
            if (oldState != newState || oldState != expected) return 1;
        }
    }
    puts("PASS: primitive, concrete generic, optional and invalid metadata lookups match");
    return 0;
}
