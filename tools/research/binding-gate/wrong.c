// Negative control: exports the same newer SwiftCore names, but with a wrong
// implementation. A client placed here must fail the lookup comparison, so a
// PASS proves the client was bound to its declared provider.
#include <stddef.h>

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext2(const char *name, size_t size, const void *context, const void *const *arguments);

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContextInMetadataState2(const char *name, size_t size, const void *context, const void *const *arguments);

const void * __attribute__((swiftcall))
swift_getOpaqueTypeMetadata2(const void *pointer, const void *context, size_t length, const void *arguments);

const void * __attribute__((swiftcall))
swift_getOpaqueTypeConformance2(const void *metadata, const char *name, size_t size, size_t start, const void *arguments);

const void * __attribute__((swiftcall))
swift_conformsToProtocol2(const void *type, const void *protocol, const void *context);

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext2(const char *name, size_t size, const void *context, const void *const *arguments) {
    (void)name; (void)size; (void)context; (void)arguments;
    return (const void *)0x1; /* sentinel: deliberately not real metadata */
}

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContextInMetadataState2(const char *name, size_t size, const void *context, const void *const *arguments) {
    (void)context; (void)arguments;
    return swift_getTypeByMangledNameInContext2(name, size, context, arguments);
}

const void * __attribute__((swiftcall))
swift_getOpaqueTypeMetadata2(const void *pointer, const void *context, size_t length, const void *arguments) {
    (void)pointer; (void)context; (void)length; (void)arguments;
    return (const void *)0x1;
}

const void * __attribute__((swiftcall))
swift_getOpaqueTypeConformance2(const void *metadata, const char *name, size_t size, size_t start, const void *arguments) {
    (void)metadata; (void)name; (void)size; (void)start; (void)arguments;
    return (const void *)0x1;
}

const void * __attribute__((swiftcall))
swift_conformsToProtocol2(const void *type, const void *protocol, const void *context) {
    (void)type; (void)protocol; (void)context;
    return (const void *)0x1;
}
