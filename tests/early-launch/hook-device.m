#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

@interface OmniKitExecutionIdentity : NSObject
@property (nonatomic, getter=isEmbeddedApplication) BOOL embeddedApplication;
@property (nonatomic, copy) NSString *embeddedApplicationIdentifier;
@end
@implementation OmniKitExecutionIdentity
@end

@interface FBProcessExecutionContext : NSObject
@property (nonatomic, strong) OmniKitExecutionIdentity *identity;
@property (nonatomic, copy) NSDictionary *environment;
@end
@implementation FBProcessExecutionContext
@end

static void require(BOOL condition, NSString *message) {
    if (!condition) { NSLog(@"FAIL: %@", message); exit(1); }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        require(argc == 2, @"fixture path required");
        CFStringRef domain = CFSTR("com.nurssssky.omnikit");
        NSArray *keys = @[@"earlyLaunchEnabled", @"earlyLaunchLibraries", @"enabled", @"earlyLaunchApplications"];
        NSMutableArray *saved = [NSMutableArray array];
        for (NSString *key in keys) {
            id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, domain));
            [saved addObject:value ?: NSNull.null];
        }
        NSString *library = [NSString stringWithUTF8String:argv[1]];
        NSDictionary *apps = @{@"example.omnikit.fixture": @[library]};
        CFPreferencesSetAppValue(CFSTR("enabled"), kCFBooleanTrue, domain);
        CFPreferencesSetAppValue(CFSTR("earlyLaunchLibraries"), (__bridge CFDictionaryRef)apps, domain);
        CFPreferencesSetAppValue(CFSTR("earlyLaunchEnabled"), kCFBooleanFalse, domain);
        OmniKitExecutionIdentity *identity = [OmniKitExecutionIdentity new];
        identity.embeddedApplication = YES;
        identity.embeddedApplicationIdentifier = @"example.omnikit.fixture";
        FBProcessExecutionContext *context = [FBProcessExecutionContext new];
        context.identity = identity;
        NSDictionary *input = @{@"KEEP": @"preserved", @"DYLD_INSERT_LIBRARIES": @"/existing.dylib"};
        context.environment = input;
        BOOL disabledUnchanged = [context.environment isEqual:input];
        CFPreferencesSetAppValue(CFSTR("earlyLaunchEnabled"), kCFBooleanTrue, domain);
        context.environment = input;
        NSString *expected = [@"/existing.dylib:" stringByAppendingString:library];
        BOOL injected = [context.environment[@"DYLD_INSERT_LIBRARIES"] isEqual:expected];
        BOOL preserved = [context.environment[@"KEEP"] isEqual:@"preserved"];
        CFPreferencesSetAppValue(CFSTR("earlyLaunchLibraries"), NULL, domain);
        CFPreferencesSetAppValue(CFSTR("earlyLaunchApplications"), CFSTR("example.omnikit.fixture"), domain);
        context.environment = input;
        NSString *automatic = context.environment[@"DYLD_INSERT_LIBRARIES"];
        BOOL automaticSelected = [automatic containsString:@"/var/jb/Library/OmniKit/libswift_errno.dylib"] &&
                                 [automatic containsString:@"/var/jb/Library/OmniKit/libswift_signal.dylib"] &&
                                 [automatic containsString:@"/var/jb/Library/OmniKit/libswift_stdio.dylib"];
        identity.embeddedApplicationIdentifier = @"example.omnikit.other";
        context.environment = input;
        BOOL otherUnchanged = [context.environment isEqual:input];
        identity.embeddedApplicationIdentifier = @"example.omnikit.fixture";
        identity.embeddedApplication = NO;
        context.environment = input;
        BOOL nonAppUnchanged = [context.environment isEqual:input];
        identity.embeddedApplication = YES;
        CFPreferencesSetAppValue(CFSTR("enabled"), kCFBooleanFalse, domain);
        context.environment = input;
        BOOL globalDisabled = [context.environment isEqual:input];
        for (NSUInteger i = 0; i < keys.count; i++) {
            id value = saved[i];
            CFPreferencesSetAppValue((__bridge CFStringRef)keys[i], value == NSNull.null ? NULL : (__bridge CFPropertyListRef)value, domain);
        }
        require(disabledUnchanged, @"disabled leaves environment intact");
        require(injected, @"selected application receives library");
        require(preserved, @"other environment is preserved");
        require(automaticSelected, @"selected application receives absent Swift libraries");
        require(otherUnchanged, @"other application is unchanged");
        require(nonAppUnchanged, @"non-application is unchanged");
        require(globalDisabled, @"global switch disables hook");
        puts("PASS: native early launch hook");
    }
}
