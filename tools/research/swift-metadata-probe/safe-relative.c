#include <mach/mach.h>

#include <stdbool.h>
#include <stdint.h>

bool omnikit_read_bytes(const void *source, void *destination, size_t length) {
    if (!source || !destination || !length || (uintptr_t)source > UINTPTR_MAX - (length - 1)) return false;
    vm_size_t copied = 0;
    kern_return_t status = vm_read_overwrite(mach_task_self(), (vm_address_t)source,
        length, (vm_address_t)destination, &copied);
    return status == KERN_SUCCESS && copied == length;
}

// Read one indirect relative reference without dereferencing an invalid address.
bool omnikit_read_relative_pointer(const void *field, int32_t offset, const void **result) {
    if (!field || !result) return false;
    uintptr_t base = (uintptr_t)field;
    uintptr_t address;
    if (offset >= 0) {
        if (base > UINTPTR_MAX - (uint32_t)offset) return false;
        address = base + (uint32_t)offset;
    } else {
        uint64_t distance = (uint64_t)(-(int64_t)offset);
        if (base < distance) return false;
        address = base - (uintptr_t)distance;
    }
    const void *value = NULL;
    if (!omnikit_read_bytes((const void *)address, &value, sizeof(value))) return false;
    *result = value;
    return true;
}
