/* arm64 client that imports `_$ss20__StaticArrayStorageCN` from libswiftCore,
 * the same two-level chained-fixup import Claude has, and prints the address
 * dyld bound it to. The asm spelling keeps the Swift symbol name exact. */
#include <stdio.h>

extern const void *const staticStorageClassMetadata __asm__("_$ss20__StaticArrayStorageCN");

int main(void) {
    printf("static-storage-metadata: %p\n", staticStorageClassMetadata);
    return 0;
}
