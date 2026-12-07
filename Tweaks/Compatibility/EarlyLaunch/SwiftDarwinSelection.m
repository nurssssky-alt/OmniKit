#import "SwiftDarwinSelection.h"
#import <dlfcn.h>
#import <errno.h>
#import <unistd.h>

BOOL OmniKitSystemLibraryMissing(const char *path) {
    static BOOL (*cacheContainsPath)(const char *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cacheContainsPath = dlsym(RTLD_DEFAULT, "_dyld_shared_cache_contains_path"); });
    if (!cacheContainsPath || cacheContainsPath(path)) return NO;
    return access(path, F_OK) != 0 && errno == ENOENT;
}

NSArray<NSString *> *OmniKitSwiftDarwinLibraries(id selection, NSString *identifier, BOOL (*isMissing)(const char *)) {
    if (![selection isKindOfClass:NSString.class] || ![identifier isKindOfClass:NSString.class] || !isMissing) return @[];
    NSMutableCharacterSet *separators = [NSCharacterSet.whitespaceAndNewlineCharacterSet mutableCopy];
    [separators addCharactersInString:@","];
    NSArray *identifiers = [(NSString *)selection componentsSeparatedByCharactersInSet:separators];
    if (![identifiers containsObject:identifier]) return @[];
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *name in @[@"errno", @"signal", @"stdio"]) {
        NSString *systemPath = [NSString stringWithFormat:@"/usr/lib/swift/libswift_%@.dylib", name];
        if (isMissing(systemPath.fileSystemRepresentation)) {
            [result addObject:[NSString stringWithFormat:@"/var/jb/Library/OmniKit/libswift_%@.dylib", name]];
        }
    }
    return result;
}
