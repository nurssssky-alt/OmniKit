// The v2 entry points use signed descriptors on arm64e. Only plain arm64
// descriptors are passed unchanged to the original system Swift runtime.
// Keep C vs Swift calling conventions and the full pointer-width indices.
#include <stddef.h>
#include <stdint.h>

#if !defined(__aarch64__) || defined(__arm64e__)
#error This experiment is restricted to arm64 without pointer authentication.
#endif

extern const void *swift_conformsToProtocol(const void *, const void *);

const void *swift_conformsToProtocol2(const void *metadata, const void *protocol) {
    return swift_conformsToProtocol(metadata, protocol);
}

extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *, size_t, const void *, const void *const *);

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext2(const char *name, size_t length,
                                    const void *context, const void *const *arguments) {
    return swift_getTypeByMangledNameInContext(name, length, context, arguments);
}

extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContextInMetadataState(size_t, const char *, size_t,
                                                  const void *, const void *const *);

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContextInMetadataState2(size_t state, const char *name,
                                                    size_t length, const void *context,
                                                    const void *const *arguments) {
    return swift_getTypeByMangledNameInContextInMetadataState(state, name, length,
                                                              context, arguments);
}

extern const void * __attribute__((swiftcall))
swift_getOpaqueTypeConformance(const void *const *, const void *, size_t);

const void * __attribute__((swiftcall))
swift_getOpaqueTypeConformance2(const void *const *arguments, const void *descriptor,
                                size_t index) {
    return swift_getOpaqueTypeConformance(arguments, descriptor, index);
}

typedef struct {
    const void *value;
    uintptr_t state;
} MetadataResponse;

extern MetadataResponse __attribute__((swiftcall))
swift_getOpaqueTypeMetadata(uintptr_t, const void *const *, const void *, uintptr_t);

MetadataResponse __attribute__((swiftcall))
swift_getOpaqueTypeMetadata2(uintptr_t request, const void *const *arguments,
                             const void *descriptor, uintptr_t index) {
    return swift_getOpaqueTypeMetadata(request, arguments, descriptor, index);
}
