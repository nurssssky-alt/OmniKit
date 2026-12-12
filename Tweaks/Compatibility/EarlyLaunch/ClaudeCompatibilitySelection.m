#import "ClaudeCompatibilitySelection.h"

NSArray<NSString *> *OmniKitClaudeCompatibilityLibraries(id selection, NSString *bundleIdentifier, BOOL (*isMissing)(const char *)) {
    if (![selection isKindOfClass:NSString.class] || ![bundleIdentifier isEqualToString:@"com.anthropic.claude"] || !isMissing) return @[];

    NSMutableCharacterSet *separators = [NSCharacterSet.whitespaceAndNewlineCharacterSet mutableCopy];
    [separators addCharactersInString:@","];
    NSArray *identifiers = [(NSString *)selection componentsSeparatedByCharactersInSet:separators];
    if (![identifiers containsObject:bundleIdentifier]) return @[];

    NSDictionary<NSString *, NSString *> *adapters = @{
        @"/System/Library/Frameworks/Symbols.framework/Symbols": @"/var/jb/Library/OmniKit/libOmniKitSymbols.dylib",
        @"/usr/lib/swift/libswiftObservation.dylib": @"/var/jb/Library/OmniKit/libswiftObservation.dylib",
        @"/usr/lib/swift/libswiftSynchronization.dylib": @"/var/jb/Library/OmniKit/libswiftSynchronization.dylib",
    };
    NSMutableArray<NSString *> *result = [NSMutableArray arrayWithCapacity:adapters.count];
    for (NSString *systemPath in adapters) {
        if (isMissing(systemPath.fileSystemRepresentation)) [result addObject:adapters[systemPath]];
    }
    return result;
}
