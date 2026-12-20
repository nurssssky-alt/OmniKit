/* Real bodies for the Swift 6 entry points the libswiftCore carrier exports.
 *
 * `auto-carriers.py` gave every symbol Claude imports that the iOS 16.5
 * `libswiftCore.tbd` omits a zero data slot, which is fine for a data
 * placeholder but raises SIGILL when the process actually calls it. The
 * functions below replace the zero aliases with the implementations from
 * OmniKit's existing research libraries:
 *
 * - the five v2 metadata requests (Tweaks/Compatibility/SwiftCore/Metadata/
 *   SwiftMetadata.c, the same bodies as libOmniKitSwiftMetadata),
 * - `swift_willThrowTypedImpl` and `swift_getExtendedFunctionTypeMetadata`
 *   (tools/research/runtime-functions-probe/runtime.c, the same bodies as
 *   libOmniKitRuntimeFunctions).
 *
 * Everything they reference (`swift_conformsToProtocol`, the
 * `swift_getTypeByMangledNameInContext*` / `swift_getOpaqueType*` /
 * `swift_getFunctionTypeMetadata*` entry points, `swift_allocError`,
 * `swift_errorRelease`, `_swift_willThrow`) is in the 16.5 SDK
 * `libswiftCore.tbd`, so these binds resolve through the carrier's
 * `LC_REEXPORT_DYLIB libswiftCore.dylib` to the real 16.7 runtime.
 */
#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#if !defined(__aarch64__) || defined(__arm64e__)
#error This carrier is arm64 without pointer authentication only
#endif

typedef void *OpaqueValue;
typedef const void *Metadata;
typedef const void *WitnessTable;
typedef const void *FunctionTypeMetadata;

/* ---- metadata: the five v2 entry points (SwiftMetadata.c) ---- */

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

/* ---- runtime functions (runtime-functions-probe/runtime.c) ---- */

__attribute__((swiftcall))
extern void *swift_allocError(const Metadata *type, const WitnessTable *errorConformance,
                              OpaqueValue *value, bool isRethrownError);
__attribute__((swiftcall))
extern void swift_errorRelease(void *error);
/* The untyped "will throw" handler pointer. It starts NULL and the runtime's
 * untyped hook installs it, so the fallback below calls the loaded pointer
 * only when it is present. */
extern void (*_swift_willThrow)(void *);
__attribute__((swiftcall))
extern FunctionTypeMetadata swift_getFunctionTypeMetadata(
    unsigned long flags, unsigned long diffKind, const Metadata **parameters,
    const uint32_t *parameterFlags, const Metadata *result);
__attribute__((swiftcall))
extern FunctionTypeMetadata swift_getFunctionTypeMetadataGlobalActor(
    unsigned long flags, unsigned long diffKind, const Metadata **parameters,
    const uint32_t *parameterFlags, const Metadata *result, const Metadata *globalActor);

/* Swift 6's `swift_willThrowTypedImpl` reads an atomic handler pointer that
 * starts NULL and is installed by the Swift 6 runtime (not part of this
 * carrier). With no handler installed it stays NULL. */
static _Atomic(void (*)(OpaqueValue *, const Metadata *, const WitnessTable *)) willThrowHandler;

__attribute__((swiftcall))
void swift_willThrowTypedImpl(OpaqueValue *value, const Metadata *type,
                              const WitnessTable *errorConformance) {
    void (*handler)(OpaqueValue *, const Metadata *, const WitnessTable *) =
        atomic_load_explicit(&willThrowHandler, memory_order_acquire);
    if (handler) {
        handler(value, type, errorConformance);
        return;
    }

    void (*willThrowHook)(void *) = _swift_willThrow;
    if (!willThrowHook) return;

    void *box = swift_allocError(type, errorConformance, value, false);
    willThrowHook(box);
    swift_errorRelease(box);
}

__attribute__((swiftcall))
FunctionTypeMetadata swift_getExtendedFunctionTypeMetadata(
    unsigned long flags, unsigned long diffKind, const Metadata **parameters,
    const uint32_t *parameterFlags, const Metadata *result, const Metadata *globalActor,
    uint32_t extendedFlags, const Metadata *thrownError) {
    (void)extendedFlags;
    (void)thrownError;
    if (globalActor) {
        return swift_getFunctionTypeMetadataGlobalActor(
            flags, diffKind, parameters, parameterFlags, result, globalActor);
    }
    return swift_getFunctionTypeMetadata(flags, diffKind, parameters, parameterFlags, result);
}
