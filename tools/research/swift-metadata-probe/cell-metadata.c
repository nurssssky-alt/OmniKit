#include <dlfcn.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *, size_t, const void *, const void *const *);
typedef struct { const void *value; uintptr_t state; } MetadataResponse;
typedef MetadataResponse (__attribute__((swiftcall)) *CellAccessor)(uintptr_t, const void *);

extern bool omnikit_read_bytes(const void *, void *, size_t);
extern bool omnikit_read_relative_pointer(const void *, int32_t, const void **);

// Research control for symbolic names emitted by our owned fixture.
const void *omnikit_cell_metadata(const char *name, size_t length) {
    if (!name || length < 8 || length > 128) return NULL;
    unsigned char snapshot[128];
    if (!omnikit_read_bytes(name, snapshot, length) || snapshot[0] != 2 ||
        snapshot[5] != 'y' || snapshot[length - 1] != 'G') return NULL;
    int32_t offset;
    memcpy(&offset, snapshot + 1, sizeof(offset));
    const void *descriptor = dlsym(RTLD_DEFAULT, "$s15Synchronization5_CellVMn");
    CellAccessor accessor = (CellAccessor)dlsym(RTLD_DEFAULT, "$s15Synchronization5_CellVMa");
    if (!descriptor || !accessor) return NULL;
    const void *referenced;
    if (!omnikit_read_relative_pointer(name + 1, offset, &referenced) || referenced != descriptor) return NULL;
    const void *element = swift_getTypeByMangledNameInContext(name + 6, length - 7, NULL, NULL);
    if (!element) return NULL;
    return accessor(0, element).value;
}
