// Runtime entry points that iOS 16.7's `libswiftCore` does not export:
// `swift_willThrowTypedImpl` and `swift_getExtendedFunctionTypeMetadata`.
//
// Both are strong imports of Swift 6 binaries (`claude-requirements.json`
// lists them under `SwiftCore.RuntimeFunctions`), so a client built by a
// newer Swift toolchain cannot launch on an iOS 16.7 system Swift runtime
// without a provider for them.
//
// The implementations are deliberately thin:
//
// - `swift_willThrowTypedImpl` is the typed `willThrow` hook. Swift 6 keeps
//   the current handler in an atomic function pointer and calls it with the
//   thrown value, its type and its `Error` conformance witness. When no typed
//   hook is installed (our only case) it forwards through the untyped
//   `_swift_willThrow` handler pointer the iOS 16 runtime already has: box the
//   value with `swift_allocError`, call the untyped handler if it is non-NULL,
//   then `swift_errorRelease`, which is observationally identical to
//   `swift_willThrow` and leaves no leak.
//
// - `swift_getExtendedFunctionTypeMetadata` is the function-type metadata
//   entry point for function types with a global actor or a thrown error
//   conformance. iOS 16's `libswiftCore` has no extended variant; the two
//   older entry points cover the actor case (`...MetadataGlobalActor`) and
//   the plain case (`...Metadata`). `extendedFlags` and `thrownError` carry
//   information the system runtime cannot represent, so they are ignored.

#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef void *OpaqueValue;
typedef const void *Metadata;
typedef const void *WitnessTable;
typedef const void *FunctionTypeMetadata;

// Existing entry points from the 16.5 SDK `libswiftCore.tbd`. Their
// signatures match Swift 6's `swift/Runtime/Metadata.h` and
// `RuntimeFunctions.def`.
__attribute__((swiftcall))
extern void *swift_allocError(const Metadata *type, const WitnessTable *errorConformance,
                              OpaqueValue *value, bool isRethrownError);
__attribute__((swiftcall))
extern void swift_errorRelease(void *error);
// `_swift_willThrow` is the untyped "will throw" handler *pointer*, a data
// symbol that `swift_willThrow` loads and calls if it is non-NULL. It starts
// NULL and is installed by the runtime's untyped hook, so the Swift 6 fallback
// below calls the loaded pointer only when it is present.
extern void (*_swift_willThrow)(void *);
__attribute__((swiftcall))
extern FunctionTypeMetadata swift_getFunctionTypeMetadata(
    unsigned long flags, unsigned long diffKind, const Metadata **parameters,
    const uint32_t *parameterFlags, const Metadata *result);
__attribute__((swiftcall))
extern FunctionTypeMetadata swift_getFunctionTypeMetadataGlobalActor(
    unsigned long flags, unsigned long diffKind, const Metadata **parameters,
    const uint32_t *parameterFlags, const Metadata *result, const Metadata *globalActor);

// Swift 6's `swift_willThrowTypedImpl` reads an atomic handler pointer that
// starts NULL and is installed by the Swift 6 runtime (not part of this
// probe). With no handler installed the pointer stays NULL forever.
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

    // No typed handler: the untyped `_swift_willThrow` hook installed by the
    // iOS 16 runtime is still allowed to observe the throw, exactly as
    // `swift_willThrow` does. On a runtime that leaves `_swift_willThrow` NULL
    // there is nothing to notify and nothing to release.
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
