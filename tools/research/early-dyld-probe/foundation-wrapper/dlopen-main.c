#include <dlfcn.h>
#include <stdio.h>
int omnikit_foundation_probe(void);
int main(void) {
    Dl_info info = {0};
    void *handle = dlopen("/System/Library/Frameworks/Foundation.framework/Foundation", RTLD_NOW | RTLD_LOCAL);
    if (!handle) { printf("dlopen failed: %s\n", dlerror()); return 2; }
    void *marker = dlsym(handle, "omnikit_foundation_probe");
    void *system = dlsym(handle, "NSClassFromString");
    if (marker) dladdr(marker, &info);
    printf("marker=%d system=%d marker-provider=%s\n", marker != NULL, system != NULL, info.dli_fname ? info.dli_fname : "unknown");
    return omnikit_foundation_probe() == 73 ? 0 : 1;
}
