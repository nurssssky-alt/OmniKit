#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    void *handle = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!handle) {
        puts(dlerror());
        return 1;
    }
    puts("PASS: dlopen");
    dlclose(handle);
    return 0;
}
