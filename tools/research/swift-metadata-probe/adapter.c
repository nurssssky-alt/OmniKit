#include <stddef.h>

#if !defined(__aarch64__) || defined(__arm64e__)
#error This experiment is restricted to arm64 without pointer authentication.
#endif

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
