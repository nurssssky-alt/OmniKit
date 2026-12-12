// Standalone legacy probes compile this single translation unit. Keep the
// optional Cell experiment out of the packaged implementation.
#if defined(OMNIKIT_TEST_CELL_FALLBACK)
#define swift_getTypeByMangledNameInContext2 omnikit_probe_lookup
#endif

#include "../../../Tweaks/Compatibility/SwiftCore/Metadata/SwiftMetadata.c"

#if defined(OMNIKIT_TEST_CELL_FALLBACK)
#undef swift_getTypeByMangledNameInContext2
extern const void *omnikit_cell_metadata(const char *, size_t);

const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext2(const char *name, size_t length,
                                    const void *context, const void *const *arguments) {
    const void *value = omnikit_probe_lookup(name, length, context, arguments);
    if (!value && !context && !arguments) return omnikit_cell_metadata(name, length);
    return value;
}
#endif
