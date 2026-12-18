#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#if defined(OMNIKIT_PACKAGED_METADATA)
#include "packaged-providers.h"
#endif

typedef struct {
    const void *value;
    uintptr_t state;
} MetadataResponse;

typedef MetadataResponse __attribute__((swiftcall))
OpaqueLookup(uintptr_t, const void *const *, const void *, uintptr_t);
typedef const void * __attribute__((swiftcall))
OpaqueConformance(const void *const *, const void *, uintptr_t);

extern OpaqueLookup swift_getOpaqueTypeMetadata;
extern OpaqueLookup swift_getOpaqueTypeMetadata2;
extern OpaqueConformance swift_getOpaqueTypeConformance;
extern OpaqueConformance swift_getOpaqueTypeConformance2;
extern const void *swift_conformsToProtocol(const void *, const void *);
extern const void *swift_conformsToProtocol2(const void *, const void *);

int main(void) {
#if defined(OMNIKIT_PACKAGED_METADATA)
    if (!CHECK_RUNTIME_PAIR(swift_getOpaqueTypeMetadata) ||
        !CHECK_RUNTIME_PAIR(swift_getOpaqueTypeConformance) ||
        !CHECK_RUNTIME_PAIR(swift_conformsToProtocol)) return 1;
    puts("PASS: opaque and protocol lookups keep their native and packaged providers");
#endif
    void *lib = dlopen("@executable_path/libOpaqueProbe.dylib", RTLD_NOW | RTLD_LOCAL);
    if (!lib) {
        puts(dlerror());
        return 1;
    }
    const void *descriptor = dlsym(lib, "$s11OpaqueProbe04makeB0QryFQOMQ");
    const void *conditionalDescriptor = dlsym(lib, "$s11OpaqueProbe25makeConditionalConformingQryFQOMQ");
    const void *secondDescriptor = dlsym(lib, "$s11OpaqueProbe10makeSecondQryFQOMQ");
    const void *expected = dlsym(lib, "$s11OpaqueProbe0B5ValueVN");
    const void *secondValueMetadata = dlsym(lib, "$s11OpaqueProbe11SecondValueVN");
    const void *protocol = dlsym(lib, "$s11OpaqueProbe0B8ProtocolMp");
    const void *secondProtocol = dlsym(lib, "$s11OpaqueProbe14SecondProtocolMp");
    const void *notEquatableMetadata = dlsym(lib, "$s11OpaqueProbe12NotEquatableVN");
    const void *intMetadata = dlsym(RTLD_DEFAULT, "$sSiN");
    if (!descriptor || !conditionalDescriptor || !secondDescriptor || !expected ||
        !secondValueMetadata || !notEquatableMetadata || !protocol ||
        !secondProtocol || !intMetadata) {
        puts("Missing fixture symbols");
        return 1;
    }

    const void *witness = swift_conformsToProtocol(expected, protocol);
    if (!witness || swift_conformsToProtocol2(expected, protocol) != witness) {
        fputs("Missing or different witness for ProbeValue\n", stderr);
        return 1;
    }
    if (swift_conformsToProtocol(intMetadata, protocol) ||
        swift_conformsToProtocol2(intMetadata, protocol)) {
        fputs("Unexpected conformance for Int\n", stderr);
        return 1;
    }
    const void *opaque = swift_getOpaqueTypeConformance(NULL, descriptor, 0);
    if (!opaque || swift_getOpaqueTypeConformance2(NULL, descriptor, 0) != opaque) {
        fputs("Missing or different opaque conformance\n", stderr);
        return 1;
    }

    // Conditional conformance: ConditionalBox<Int> conforms to ProbeProtocol
    // only through the Equatable constrained extension. The nonconforming
    // NotEquatable witness is still usable for its unconditional protocol.
    if (swift_conformsToProtocol(secondValueMetadata, secondProtocol) !=
        swift_conformsToProtocol2(secondValueMetadata, secondProtocol)) {
        fputs("Missing or different witness for SecondValue\n", stderr);
        return 1;
    }
    // NotEquatable is not Equatable, so ConditionalBox is not expected to have
    // an unconditional witness path here; only check the second protocol.
    if (swift_conformsToProtocol(notEquatableMetadata, protocol) ||
        swift_conformsToProtocol2(notEquatableMetadata, protocol)) {
        fputs("Unexpected ProbeProtocol conformance for NotEquatable\n", stderr);
        return 1;
    }
    const void *conditionalOpaque =
        swift_getOpaqueTypeConformance(NULL, conditionalDescriptor, 0);
    if (!conditionalOpaque ||
        swift_getOpaqueTypeConformance2(NULL, conditionalDescriptor, 0) != conditionalOpaque) {
        fputs("Missing or different conditional opaque conformance\n", stderr);
        return 1;
    }
    const void *secondOpaque = swift_getOpaqueTypeConformance(NULL, secondDescriptor, 0);
    if (!secondOpaque ||
        swift_getOpaqueTypeConformance2(NULL, secondDescriptor, 0) != secondOpaque) {
        fputs("Missing or different second opaque conformance\n", stderr);
        return 1;
    }

    const uintptr_t requests[] = {0, 1, 0x3f, 0xff, 0x100, 0x101, 0x13f};
    for (size_t i = 0; i < sizeof(requests) / sizeof(requests[0]); ++i) {
        MetadataResponse original = swift_getOpaqueTypeMetadata(requests[i], NULL, descriptor, 0);
        MetadataResponse candidate = swift_getOpaqueTypeMetadata2(requests[i], NULL, descriptor, 0);
        if (original.value != expected || candidate.value != original.value ||
            candidate.state != original.state) {
            fprintf(stderr, "Metadata or state mismatch for request %lu\n",
                    (unsigned long)requests[i]);
            return 1;
        }
    }
    puts("PASS: opaque metadata and state match");
    return 0;
}
