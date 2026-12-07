#import <Foundation/Foundation.h>
#import "EarlyLaunchPolicy.h"

static void check(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"FAIL: %@", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        char directory[] = "/tmp/omnikit-early-policy.XXXXXX";
        check(mkdtemp(directory) != NULL, @"create temporary directory");
        NSString *root = [[NSString stringWithUTF8String:directory] stringByAppendingString:@"/"];
        NSString *library = [root stringByAppendingString:@"fixture.dylib"];
        NSFileManager *fm = NSFileManager.defaultManager;
        check([fm createFileAtPath:library contents:[NSData data] attributes:nil], @"create fixture");
        NSDictionary *env = @{ @"KEEP": @"value", @"DYLD_INSERT_LIBRARIES": @"/existing.dylib" };
        NSDictionary *apps = @{ @"test.app": @[library, library, @"/outside.dylib", [root stringByAppendingString:@"../escape"], [root stringByAppendingString:@"missing"]] };
        NSNumber *yes = [NSNumber numberWithBool:YES];
        check(OmniKitEarlyLaunchEnvironment(env, nil, apps, @"test.app") == env, @"disabled by default");
        check(OmniKitEarlyLaunchEnvironment(env, @1, apps, @"test.app") == env, @"requires boolean");
        check(OmniKitEarlyLaunchEnvironment(env, yes, apps, @"other.app") == env, @"exact app identity");
        NSDictionary *result = OmniKitEarlyLaunchEnvironment(env, yes, apps, @"test.app");
        check([result[@"KEEP"] isEqual:@"value"], @"preserve environment");
        check([result[@"DYLD_INSERT_LIBRARIES"] isEqual:[@"/existing.dylib:" stringByAppendingString:library]], @"append only valid unique library");
        check(OmniKitEarlyLaunchEnvironment(result, yes, apps, @"test.app") == result, @"idempotent");
        NSDictionary *invalid = @{ @"DYLD_INSERT_LIBRARIES": @42 };
        check(OmniKitEarlyLaunchEnvironment(invalid, yes, apps, @"test.app") == invalid, @"reject invalid existing value");
        [fm removeItemAtPath:library error:NULL];
        [fm removeItemAtPath:root error:NULL];
        NSLog(@"Early launch policy tests passed");
    }
    return 0;
}
