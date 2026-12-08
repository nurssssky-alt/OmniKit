#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
void *make_owned_probe_class(void) {
    void *handle = dlopen("/usr/lib/swift/libswiftCore.dylib", RTLD_NOW | RTLD_LOCAL);
    if (!handle) return NULL;
    Class storage = (__bridge Class)dlsym(handle, "$ss20__StaticArrayStorageCN");
    Class base = storage ? class_getSuperclass(storage) : Nil;
    if (!base) return NULL;
    Class candidate = objc_allocateClassPair(base, "OmniKitOwnedArrayProbe", 0);
    if (!candidate) return NULL;
    objc_registerClassPair(candidate);
    return (__bridge void *)candidate;
}
