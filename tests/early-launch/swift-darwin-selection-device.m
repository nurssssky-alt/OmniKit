#import <Foundation/Foundation.h>
#import "SwiftDarwinSelection.h"

int main(void) {
    @autoreleasepool {
        if (OmniKitSystemLibraryMissing("/usr/lib/libSystem.B.dylib")) {
            NSLog(@"FAIL: a cached system library was treated as missing");
            return 1;
        }
        NSArray *paths = OmniKitSwiftDarwinLibraries(@"fixture.one, fixture.two", @"fixture.two", OmniKitSystemLibraryMissing);
        if (paths.count != 3) {
            NSLog(@"FAIL: expected three missing Swift Darwin libraries on this iPadOS 16 device, got %lu", (unsigned long)paths.count);
            return 1;
        }
        NSLog(@"PASS: device detects cached and absent Swift libraries");
    }
}
