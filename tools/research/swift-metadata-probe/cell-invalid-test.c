#include <assert.h>
#include <stddef.h>

extern const void *omnikit_cell_metadata(const char *, size_t);
const void * __attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *name, size_t length,
                                   const void *context, const void *const *arguments) {
    (void)name; (void)length; (void)context; (void)arguments;
    return NULL;
}
int main(void) {
    const char malformed[8] = { 0 };
    assert(!omnikit_cell_metadata((const char *)1, 8));
    assert(!omnikit_cell_metadata(malformed, sizeof(malformed)));
    assert(!omnikit_cell_metadata(malformed, 129));
    return 0;
}
