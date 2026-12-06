#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
typedef struct { const void *value; uintptr_t state; } MetadataResponse;
extern MetadataResponse __attribute__((swiftcall)) swift_getOpaqueTypeMetadata(uintptr_t, const void *const *, const void *, unsigned);
extern MetadataResponse __attribute__((swiftcall)) swift_getOpaqueTypeMetadata2(uintptr_t, const void *const *, const void *, unsigned);
int main(void) {
 void *lib = dlopen("libOpaqueProbe.dylib", RTLD_NOW | RTLD_LOCAL);
 if (!lib) { puts(dlerror()); return 1; }
 const void *descriptor = dlsym(lib, "$s11OpaqueProbe04makeB0QryFQOMQ");
 const void *expected = dlsym(lib, "$s11OpaqueProbe0B5ValueVN");
 if (!descriptor || !expected) { puts("missing fixture symbols"); return 1; }
 const uintptr_t requests[] = {0, 1, 0x3f, 0xff, 0x100, 0x101, 0x13f};
 for (size_t i = 0; i < sizeof(requests) / sizeof(requests[0]); ++i) {
  MetadataResponse a = swift_getOpaqueTypeMetadata(requests[i], NULL, descriptor, 0);
  MetadataResponse b = swift_getOpaqueTypeMetadata2(requests[i], NULL, descriptor, 0);
  if (a.value != expected || b.value != a.value || b.state != a.state) return 1;
 }
 puts("PASS: opaque metadata and state match"); return 0;
}
