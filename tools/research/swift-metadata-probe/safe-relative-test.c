#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
extern bool omnikit_read_bytes(const void *, void *, size_t);
extern bool omnikit_read_relative_pointer(const void *, int32_t, const void **);
int main(void) {
    int value = 42;
    int copied = 0;
    assert(omnikit_read_bytes(&value, &copied, sizeof(copied)) && copied == 42);
    assert(!omnikit_read_bytes((void *)1, &copied, sizeof(copied)));
    assert(!omnikit_read_bytes((void *)(UINTPTR_MAX - 1), &copied, sizeof(copied)));
    assert(!omnikit_read_bytes(&value, &copied, 0));
    const void *slots[2] = { &value, 0 };
    const void *out = 0;
    assert(omnikit_read_relative_pointer(&slots[1], -(int32_t)sizeof(void *), &out));
    assert(out == &value);
    assert(!omnikit_read_relative_pointer((void *)1, -2, &out));
    assert(!omnikit_read_relative_pointer((void *)1, 0, &out));
    return 0;
}
