// Device verifier for the two iOS 16.7-missing `libswiftCore` entry points
// that `libOmniKitRuntimeFunctions.dylib` provides.
//
// Two behaviours are checked:
//
// 1. `swift_getExtendedFunctionTypeMetadata` with a NULL global actor must
//    return the same metadata pointer as the iOS 16 runtime's
//    `swift_getFunctionTypeMetadata` for a plain function type. With a
//    non-NULL global actor it forwards to `swift_getFunctionTypeMetadata
//    GlobalActor`; iOS 16 allocates function-type metadata non-idempotently
//    for the actor case, so that check only requires a live function-type
//    metadata object (kind 0x302) rather than pointer equality to a second
//    call. The function type is `(Int, Int) -> Void`: its `Void` result
//    metadata comes from the runtime's mangled-name lookup ("yt"), the two
//    `Int` arguments from "Si", and MainActor metadata from "ScM".
//
// 2. `swift_willThrowTypedImpl` must return without crashing when no typed
//    handler is installed. A concrete `Error`-conforming enum provides the
//    type metadata and the `Error` witness table; a stack `OpaqueValue`
//    buffer stands for the error value.
//
// Two iOS 16 runtime caveats recorded by this probe: the global-actor
// entries allocate fresh function-type metadata per call (so they do not
// dedupe even with a NULL actor), and Swift 6's own extended entry point
// always routes through the global-actor representation. This probe's
// library keeps the specified branch (global actor iff non-NULL), which is
// why the NULL-actor check compares against the plain entry point.
//
// The client links `libOmniKitRuntimeFunctions.dylib` as a positional input
// before the augmented `sdk-stub/usr/lib/swift/libswiftCore.tbd` (system stub
// plus the two names), so the two imports bind to the dylib.

#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef void *OpaqueValue;
typedef const void *Metadata;
typedef const void *WitnessTable;
typedef const void *FunctionTypeMetadata;

// The system runtime's plain and global-actor function-type entry points,
// declared in the 16.5 SDK `libswiftCore.tbd`.
extern FunctionTypeMetadata __attribute__((swiftcall))
swift_getFunctionTypeMetadata(unsigned long flags, unsigned long diffKind,
                              const Metadata **parameters, const uint32_t *parameterFlags,
                              const Metadata *result);
// The two names this probe supplies, plus the untyped throw hook it forwards
// through. They are provided by `libOmniKitRuntimeFunctions.dylib`.
extern FunctionTypeMetadata __attribute__((swiftcall))
swift_getExtendedFunctionTypeMetadata(unsigned long flags, unsigned long diffKind,
                                      const Metadata **parameters,
                                      const uint32_t *parameterFlags, const Metadata *result,
                                      const Metadata *globalActor, uint32_t extendedFlags,
                                      const Metadata *thrownError);
extern void __attribute__((swiftcall))
swift_willThrowTypedImpl(OpaqueValue *value, const Metadata *type,
                         const WitnessTable *errorConformance);

// Swift runtime lookups that the 16.7 system library does provide.
extern const void *__attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *name, size_t nameLength, const void *context,
                                    const void *const *genericArgs);

// Metadata and Error conformance witness table of `enum E: Error` compiled as
// module RfErr. `test-client.c` is compiled with `errtype.swift`'s object, so
// the two symbols resolve from that object.
extern const Metadata errTypeMetadata asm("_$s5RfErr1EON");
extern const WitnessTable errErrorConformance asm("_$s5RfErr1EOs5ErrorAAMc");

static const void *lookup(const char *name) {
    return swift_getTypeByMangledNameInContext(name, strlen(name), NULL, NULL);
}

static int testExtendedFunctionTypeMetadata(void) {
    const Metadata *intMetadata = lookup("Si");
    const Metadata *voidMetadata = lookup("yt");
    const Metadata *mainActorMetadata = lookup("ScM");
    if (!intMetadata || !voidMetadata || !mainActorMetadata) {
        printf("FAIL: runtime has no metadata for Int, Void or MainActor\n");
        return 1;
    }

    const Metadata *parameters[2] = {intMetadata, intMetadata};
    uint32_t parameterFlags[2] = {0, 0};

    FunctionTypeMetadata plain = swift_getFunctionTypeMetadata(0, 0, parameters, parameterFlags,
                                                               voidMetadata);
    FunctionTypeMetadata extended = swift_getExtendedFunctionTypeMetadata(
        0, 0, parameters, parameterFlags, voidMetadata, NULL, 0, NULL);

    if (!plain || !extended) {
        printf("FAIL: function type metadata is NULL (plain=%p extended=%p)\n", plain, extended);
        return 1;
    }
    if (extended != plain) {
        printf("FAIL: extended %p != plain %p for (Int, Int) -> Void with a NULL actor\n",
               extended, plain);
        return 1;
    }
    printf("PASS: swift_getExtendedFunctionTypeMetadata(NULL actor) matches plain %p\n", plain);

    // A non-NULL global actor takes the global-actor branch. The iOS 16
    // runtime allocates that metadata non-idempotently, so check that the
    // result is a live function-type metadata object (kind word low byte
    // 0x02, like the plain metadata above) rather than pointer identity.
    FunctionTypeMetadata acted = swift_getExtendedFunctionTypeMetadata(
        0, 0, parameters, parameterFlags, voidMetadata, mainActorMetadata, 0, NULL);
    if (!acted) {
        printf("FAIL: extended metadata for a MainActor function type is NULL\n");
        return 1;
    }
    uint64_t kind = *(const uint64_t *)acted;
    if ((kind & 0xff) != 0x02 || (kind & 0xff) != (*(const uint64_t *)plain & 0xff)) {
        printf("FAIL: extended MainActor metadata kind %#llx is not a function type\n",
               (unsigned long long)kind);
        return 1;
    }
    printf("PASS: swift_getExtendedFunctionTypeMetadata(MainActor) returns function-type metadata"
           " kind %#llx\n",
           (unsigned long long)kind);
    return 0;
}

static int testWillThrowTypedImpl(void) {
    // A concrete Error value: `E.x` has no payload, so a one-byte buffer with
    // the enum's tag (0 for case x) is a valid `OpaqueValue` for it.
    _Alignas(8) uint8_t value[8];
    memset(value, 0, sizeof(value));

    const Metadata *type = &errTypeMetadata;
    const WitnessTable *witness = &errErrorConformance;
    if (!type || !witness) {
        printf("FAIL: missing Error type metadata or witness table\n");
        return 1;
    }

    // No typed handler is installed: this must return without crashing.
    swift_willThrowTypedImpl((OpaqueValue *)value, type, witness);
    printf("PASS: swift_willThrowTypedImpl returns with no handler installed\n");
    return 0;
}

int main(void) {
    int failures = 0;
    failures += testExtendedFunctionTypeMetadata();
    failures += testWillThrowTypedImpl();
    if (failures) {
        printf("FAIL: %d runtime-function probes failed\n", failures);
        return 1;
    }
    printf("PASS: runtime function probes behave\n");
    return 0;
}
