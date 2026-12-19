/* Device-side check: are the 107 UIKit symbols that Claude imports but the
 * 16.5 SDK exports from libswiftUIKit.dylib actually present at runtime in
 * libswiftUIKit on iPadOS 16.7.16? Reads names from stdin, dlopens the Swift
 * UIKit overlay and prints FOUND/NOT FOUND per name. */
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    void *handle = dlopen("/usr/lib/swift/libswiftUIKit.dylib", RTLD_NOW | RTLD_GLOBAL);
    if (!handle) {
        printf("dlopen libswiftUIKit: %s\n", dlerror());
        return 1;
    }
    char line[4096];
    int total = 0, found = 0;
    while (fgets(line, sizeof line, stdin)) {
        size_t n = strlen(line);
        while (n && (line[n - 1] == '\n' || line[n - 1] == '\r')) line[--n] = 0;
        if (!n) continue;
        total++;
        void *sym = dlsym(handle, line);
        if (sym) found++;
        printf("%s %s\n", sym ? "FOUND" : "NOT FOUND", line);
    }
    printf("SUMMARY %d/%d found in libswiftUIKit.dylib\n", found, total);
    return 0;
}
