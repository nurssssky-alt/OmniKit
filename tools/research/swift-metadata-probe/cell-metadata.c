#include <dlfcn.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

extern const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *, size_t, const void *, const void *const *);
typedef struct { const void *value; uintptr_t state; } MetadataResponse;
typedef MetadataResponse (__attribute__((swiftcall)) *CellAccessor)(uintptr_t, const void *);

// Research control for symbolic names emitted by our owned fixture.
const void *omnikit_cell_metadata(const char *name, size_t length) {
    if (!name || (length != 9 && length != 12) || name[0] != 2 || name[5] != 'y') return NULL;
    int32_t offset;
    memcpy(&offset, name + 1, sizeof(offset));
    const void *descriptor = dlsym(RTLD_DEFAULT, "$s15Synchronization5_CellVMn");
    CellAccessor accessor = (CellAccessor)dlsym(RTLD_DEFAULT, "$s15Synchronization5_CellVMa");
    if (!descriptor || !accessor) return NULL;
    const void *referenced;
    memcpy(&referenced, name + 1 + offset, sizeof(referenced));
    if (referenced != descriptor) return NULL;
    const void *element = NULL;
    if (length == 9 && name[8] == 'G' &&
        (memcmp(name + 6, "Si", 2) == 0 || memcmp(name + 6, "Sb", 2) == 0)) {
        element = swift_getTypeByMangledNameInContext(name + 6, 2, NULL, NULL);
    } else if (length == 12 && name[11] == 'G' && (name[6] == 1 || name[6] == 2)) {
        element = swift_getTypeByMangledNameInContext(name + 6, 5, NULL, NULL);    }
    if (!element) return NULL;
    return accessor(0, element).value;
}
