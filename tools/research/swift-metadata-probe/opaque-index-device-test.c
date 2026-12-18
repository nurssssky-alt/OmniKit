// Device-side check: the adapter must forward the full 64-bit opaque type
// index unchanged. The client supplies the provider symbol, so the adapter's
// forwarding call reaches this stub instead of the system Swift runtime.
#include <stdio.h>
#include <stdint.h>
#include <stddef.h>

typedef struct { const void *value; uintptr_t state; } MetadataResponse;

static uintptr_t observed;
static int calls;

MetadataResponse __attribute__((swiftcall))
swift_getOpaqueTypeMetadata(uintptr_t request, const void *const *arguments,
                            const void *descriptor, uintptr_t index) {
    (void)request; (void)arguments; (void)descriptor;
    observed = index;
    calls++;
    return (MetadataResponse){ (const void *)0x1234, 3 };
}

extern MetadataResponse __attribute__((swiftcall))
swift_getOpaqueTypeMetadata2(uintptr_t, const void *const *, const void *, uintptr_t);

static int fails;

static void check(uintptr_t index) {
    MetadataResponse result = swift_getOpaqueTypeMetadata2(0, NULL, NULL, index);
    if (observed != index) {
        printf("FAIL: forwarded index 0x%llx != expected 0x%llx\n",
               (unsigned long long)observed, (unsigned long long)index);
        fails++;
    }
    if (result.value != (const void *)0x1234 || result.state != 3) {
        printf("FAIL: forwarded metadata result changed for index 0x%llx\n",
               (unsigned long long)index);
        fails++;
    }
}

int main(void) {
    check(((uintptr_t)1 << 32) | 7);
    check(0x100000007);
    check(0);
    if (fails || calls != 3) {
        printf("FAIL: opaque metadata index forwarding\n");
        return 1;
    }
    printf("PASS: opaque metadata index retains its upper 32 bits\n");
    return 0;
}
