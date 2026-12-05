#include <dlfcn.h>
#include <stdio.h>

int main(void) {
    const char *names[] = {"errno", "errno", "errno", "errno", "signal", "stdio"};
    const char *symbols[] = {
        "$s6Darwin14POSIXErrorCodeO8rawValueACSgs5Int32V_tcfC",
        "$s6Darwin14POSIXErrorCodeO8rawValues5Int32Vvg",
        "$s6Darwin14POSIXErrorCodeOMn",
        "$s6Darwin5errnos5Int32Vvg",
        "$s6Darwin7SIG_IGNyys5Int32VXCvg",
        "$s6Darwin6stderrSpySo7__sFILEVGvg"
    };
    void *darwin = dlopen("/usr/lib/swift/libswiftDarwin.dylib", RTLD_NOW);
    if (!darwin) { fprintf(stderr, "Darwin load failed: %s\n", dlerror()); return 1; }
    for (unsigned i = 0; i < sizeof(symbols) / sizeof(symbols[0]); ++i) {
        char path[256];
        snprintf(path, sizeof(path), "/var/jb/tmp/omnikit-swift-reexports/libswift_%s.dylib", names[i]);
        void *shim = dlopen(path, RTLD_NOW);
        if (!shim) { fprintf(stderr, "Shim load failed: %s\n", dlerror()); return 1; }
        void *expected = dlsym(darwin, symbols[i]);
        void *actual = dlsym(shim, symbols[i]);
        if (!expected || expected != actual) { fprintf(stderr, "Export mismatch: %s\n", symbols[i]); return 1; }
        dlclose(shim);
    }
    puts("PASS: six Swift exports resolve to the original libswiftDarwin addresses");
    return 0;
}
