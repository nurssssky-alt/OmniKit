#include <mach/mach.h>

#include <stdbool.h>
#include <stdint.h>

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
    vm_size_t copied = 0;
    const void *value = NULL;
    kern_return_t status = vm_read_overwrite(mach_task_self(), (vm_address_t)address,
        sizeof(value), (vm_address_t)&value, &copied);
    if (status != KERN_SUCCESS || copied != sizeof(value)) return false;
    *result = value;
    return true;
}
