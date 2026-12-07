#import <Foundation/Foundation.h>
#import <string.h>
#import "SwiftDarwinSelection.h"

static BOOL missing(const char *path) { return strstr(path, "signal") == NULL; }
static BOOL noneMissing(const char *path) { return NO; }
static void check(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@", message); exit(1); }
}
int main(void) {
    @autoreleasepool {
        NSArray *paths = OmniKitSwiftDarwinLibraries(@"app.one, app.two\napp.three", @"app.two", missing);
        check(paths.count == 2, @"only missing libraries selected");
        check([paths[0] hasSuffix:@"libswift_errno.dylib"] && [paths[1] hasSuffix:@"libswift_stdio.dylib"], @"expected names");
        check(OmniKitSwiftDarwinLibraries(@"app.one", @"app.on", missing).count == 0, @"exact bundle identifier");
        check(OmniKitSwiftDarwinLibraries(@"app.one", @"app.one", noneMissing).count == 0, @"existing libraries are excluded");
        check(OmniKitSwiftDarwinLibraries(@42, @"app.one", missing).count == 0, @"invalid selection");
        NSLog(@"PASS: Swift Darwin selection");
    }
}
