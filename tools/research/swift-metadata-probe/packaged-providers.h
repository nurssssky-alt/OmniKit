#pragma once

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

// Inspect the address held by the client, not the global symbol namespace.
static int supplied_by(const void *address, const char *name, const char *expected) {
    Dl_info info;
    if (!dladdr(address, &info) || !info.dli_fname) {
        fprintf(stderr, "No image found for %s\n", name);
        return 0;
    }
    const char *separator = strrchr(info.dli_fname, '/');
    const char *actual = separator ? separator + 1 : info.dli_fname;
    if (strcmp(actual, expected) != 0) {
        fprintf(stderr, "Expected %s from %s, got %s\n", name, expected, actual);
        return 0;
    }
    return 1;
}

#define CHECK_RUNTIME_PAIR(function) \
    (supplied_by((const void *)&function, #function, "libswiftCore.dylib") && \
     supplied_by((const void *)&function##2, #function "2", "libOmniKitSwiftMetadata.dylib"))
