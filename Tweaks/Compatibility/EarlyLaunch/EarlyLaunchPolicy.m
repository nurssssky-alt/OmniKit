#import "EarlyLaunchPolicy.h"
#import <CoreFoundation/CoreFoundation.h>
#import <sys/stat.h>

#ifndef OMNIKIT_EARLY_LIB_DIR
#define OMNIKIT_EARLY_LIB_DIR @"/var/jb/Library/OmniKit/"
#endif

NSDictionary *OmniKitEarlyLaunchEnvironment(NSDictionary *environment, id enabled, id applications, NSString *bundleIdentifier) {
    if (!environment || ![bundleIdentifier isKindOfClass:NSString.class] || !enabled || CFGetTypeID((__bridge CFTypeRef)enabled) != CFBooleanGetTypeID() || ![enabled boolValue] || ![applications isKindOfClass:NSDictionary.class]) return environment;
    id configured = ((NSDictionary *)applications)[bundleIdentifier];
    if (![configured isKindOfClass:NSArray.class] || [configured count] == 0) return environment;
    id existing = environment[@"DYLD_INSERT_LIBRARIES"];
    if (existing && ![existing isKindOfClass:NSString.class]) return environment;
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    if ([existing length] > 0) [paths addObjectsFromArray:[existing componentsSeparatedByString:@":"]];
    BOOL changed = NO;
    NSString *resolvedRoot = [[OMNIKIT_EARLY_LIB_DIR stringByResolvingSymlinksInPath] stringByAppendingString:@"/"];
    for (id value in configured) {
        if (![value isKindOfClass:NSString.class]) continue;
        NSString *path = value;
        if (![path hasPrefix:OMNIKIT_EARLY_LIB_DIR] || [path containsString:@":"] || ![path isEqualToString:path.stringByStandardizingPath]) continue;
        NSString *resolvedPath = path.stringByResolvingSymlinksInPath;
        struct stat info;
        if (![resolvedPath hasPrefix:resolvedRoot] || stat(resolvedPath.fileSystemRepresentation, &info) != 0 || !S_ISREG(info.st_mode) || [paths containsObject:path]) continue;
        [paths addObject:path];
        changed = YES;
    }
    if (!changed) return environment;
    NSMutableDictionary *result = [environment mutableCopy];
    result[@"DYLD_INSERT_LIBRARIES"] = [paths componentsJoinedByString:@":"];
    return result;
}
