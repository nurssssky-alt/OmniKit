#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
typedef struct { const void *value; uintptr_t state; } MetadataResponse;
extern MetadataResponse __attribute__((swiftcall)) swift_getOpaqueTypeMetadata(uintptr_t, const void *const *, const void *, uintptr_t);
extern MetadataResponse __attribute__((swiftcall)) swift_getOpaqueTypeMetadata2(uintptr_t, const void *const *, const void *, uintptr_t);
extern const void *swift_conformsToProtocol(const void *, const void *);
extern const void *swift_conformsToProtocol2(const void *, const void *);
int main(void) {
 void *lib = dlopen("libOpaqueProbe.dylib", RTLD_NOW | RTLD_LOCAL);
 if (!lib) { puts(dlerror()); return 1; }
 const void *descriptor = dlsym(lib, "$s11OpaqueProbe04makeB0QryFQOMQ");
 const void *expected = dlsym(lib, "$s11OpaqueProbe0B5ValueVN");
 const void *protocol = dlsym(lib, "$s11OpaqueProbe0B8ProtocolMp");
 const void *intMetadata = dlsym(RTLD_DEFAULT, "$sSiN");
 if (!descriptor || !expected || !protocol || !intMetadata) { puts("missing fixture symbols"); return 1; }
 const void *witness = swift_conformsToProtocol(expected, protocol);
 if (!witness || swift_conformsToProtocol2(expected, protocol) != witness) return 1;
 if (swift_conformsToProtocol(intMetadata, protocol) || swift_conformsToProtocol2(intMetadata, protocol)) return 1;
 const uintptr_t requests[] = {0, 1, 0x3f, 0xff, 0x100, 0x101, 0x13f};
 for (size_t i = 0; i < sizeof(requests) / sizeof(requests[0]); ++i) {
  MetadataResponse a = swift_getOpaqueTypeMetadata(requests[i], NULL, descriptor, 0);
  MetadataResponse b = swift_getOpaqueTypeMetadata2(requests[i], NULL, descriptor, 0);
  if (a.value != expected || b.value != a.value || b.state != a.state) return 1;
 }
 puts("PASS: opaque metadata and state match"); return 0;
}
