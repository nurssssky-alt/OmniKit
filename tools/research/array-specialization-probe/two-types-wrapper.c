#include <stdio.h>
#include <stdint.h>
extern const void *omnikit_anyobject_metadata(void);
extern void * __attribute__((swiftcall)) generic_slow_path(intptr_t, void *, const void *) __asm("_$ss12_ArrayBufferV19_getElementSlowPathyyXlSiF");
void * __attribute__((swiftcall)) omnikit_array_slow_path(intptr_t index, void *buffer) {
 static void *first; if (!first) {first=buffer; fputs("first observed\n",stderr);} else if (first==buffer) fputs("same buffer\n",stderr); else fputs("different buffer\n",stderr);
 return generic_slow_path(index, buffer, omnikit_anyobject_metadata());
}
