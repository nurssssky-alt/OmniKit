#include <assert.h>
#include <stdint.h>
#include <stddef.h>
typedef struct { const void *value; uintptr_t state; } MetadataResponse;
static uintptr_t observed;
MetadataResponse __attribute__((swiftcall)) swift_getOpaqueTypeMetadata(uintptr_t request, const void *const *arguments, const void *descriptor, uintptr_t index) {
    (void)request; (void)arguments; (void)descriptor; observed = index;
    return (MetadataResponse){ (const void *)1, 2 };
}
extern MetadataResponse __attribute__((swiftcall)) swift_getOpaqueTypeMetadata2(uintptr_t, const void *const *, const void *, uintptr_t);
int main(void) {
    uintptr_t index = ((uintptr_t)1 << 32) | 7;
    MetadataResponse result = swift_getOpaqueTypeMetadata2(0, NULL, NULL, index);
    assert(observed == index && result.value == (const void *)1 && result.state == 2);
    return 0;
}
