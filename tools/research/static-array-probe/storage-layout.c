// Read-only sanity check for the Swift 5.8 arm64 class metadata used by
// this test client. Inspect the base hierarchy before creating any literals.
#include <dlfcn.h>
#include <objc/runtime.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#if !defined(__aarch64__) || defined(__arm64e__)
#error This layout has only been checked on arm64 without pointer authentication.
#endif

typedef struct {
    uintptr_t isa, superclass, cache[2], data;
    uint32_t flags, instanceOffset, instanceSize;
    uint16_t alignmentMask, reserved;
    uint32_t classSize, classAddressPoint;
    uintptr_t descriptor, ivarDestroyer;
} SwiftClass;

_Static_assert(sizeof(SwiftClass) == 80, "Unexpected Swift class header");

typedef struct {
    SwiftClass header;
    uintptr_t arrayInit, withUnsafeBuffer, countAndCapacityOffset;
    uintptr_t baseInit, verbatimBuffer, typedBuffer, canStore, elementType, storageInit;
} ArrayClass;

extern const ArrayClass storage __asm__("_$ss20__StaticArrayStorageCN");
extern const SwiftClass base __asm__("_$ss28__ContiguousArrayStorageBaseCN");
extern const SwiftClass empty __asm__("_$ss19__EmptyArrayStorageCN");
// Take the address only. The Swift client is responsible for making the call.
extern const char bridge __asm__("_$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF");

static int suppliedBy(const void *address, const char *image) {
    Dl_info info;
    if (!dladdr(address, &info) || !info.dli_fname) return 0;
    const char *slash = strrchr(info.dli_fname, '/');
    if (strcmp(slash ? slash + 1 : info.dli_fname, image)) {
        fprintf(stderr, "Expected %s, got %s\n", image, info.dli_fname);
        return 0;
    }
    return 1;
}

static int matches(const SwiftClass *metadata, const char *name, uint32_t size, uint32_t instance) {
    if (!metadata || !metadata->descriptor || metadata->classSize != size ||
        metadata->classAddressPoint != 16 || metadata->instanceSize != instance ||
        metadata->alignmentMask != 7 || class_getInstanceSize((Class)metadata) != instance ||
        strcmp(class_getName((Class)metadata), name)) {
        fprintf(stderr, "Unverified metadata for %s\n", name);
        return 0;
    }
    return 1;
}

int main(int argc, char **argv) {
    if (argc != 2 || !suppliedBy(&bridge, argv[1]) ||
        !suppliedBy(&storage, "libOmniKitStaticArrays.dylib") ||
        !suppliedBy(&base, "libswiftCore.dylib")) return 1;
    if (!matches(&base, "Swift.__ContiguousArrayStorageBase", 160, 32) ||
        !matches(&empty, "Swift.__EmptyArrayStorage", 168, 32) ||
        !matches(&storage.header, "Swift.__StaticArrayStorage", 168, 32)) return 1;
    const SwiftClass *contiguous = (const SwiftClass *)base.superclass;
    if (!matches(contiguous, "Swift.__SwiftNativeNSArrayWithContiguousStorage", 112, 16) ||
        !matches((const SwiftClass *)contiguous->superclass, "Swift.__SwiftNativeNSArray", 104, 16)) return 1;

    if (storage.header.superclass != (uintptr_t)&base ||
        storage.countAndCapacityOffset != 16 || !storage.arrayInit || !storage.withUnsafeBuffer ||
        !storage.baseInit || !storage.verbatimBuffer || !storage.typedBuffer ||
        !storage.canStore || !storage.elementType || !storage.storageInit) return 1;
    puts("PASS: Swift array class hierarchy, field offset and vtable shape");
    return 0;
}
