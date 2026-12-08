#include <stddef.h>
extern const void * __attribute__((swiftcall)) swift_getTypeByMangledNameInContext2(const char *, size_t, const void *, const void *const *);
const void * __attribute__((swiftcall)) omnikit_compat_metadata(const char *n, size_t l, const void *c, const void *const *a) { return swift_getTypeByMangledNameInContext2(n, l, c, a); }
