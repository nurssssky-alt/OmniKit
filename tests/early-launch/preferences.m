#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <unistd.h>
#import "EarlyLaunchPreferences.h"

static BOOL readEnabled(CFStringRef domain) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("enabled"), domain);
    BOOL enabled = value && CFGetTypeID(value) == CFBooleanGetTypeID() && CFBooleanGetValue(value);
    if (value) CFRelease(value);
    return enabled;
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc == 4) {
            CFStringRef domain = (__bridge CFStringRef)[NSString stringWithUTF8String:argv[2]];
            CFStringRef notification = (__bridge CFStringRef)[NSString stringWithUTF8String:argv[3]];
            CFPreferencesSetAppValue(CFSTR("enabled"), kCFBooleanTrue, domain);
            if (!CFPreferencesAppSynchronize(domain)) return 1;
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), notification, NULL, NULL, true);
            return 0;
        }
        NSString *domainString = [NSString stringWithFormat:@"com.nurssssky.omnikit.test.%d", getpid()];
        NSString *notificationString = [domainString stringByAppendingString:@".changed"];
        CFStringRef domain = (__bridge CFStringRef)domainString;
        CFPreferencesSetAppValue(CFSTR("enabled"), kCFBooleanFalse, domain);
        if (!CFPreferencesAppSynchronize(domain)) return 1;
        OmniKitObservePreferences(domain, (__bridge CFStringRef)notificationString);
        if (readEnabled(domain)) return 1;
        NSTask *writer = [NSTask new];
        writer.executableURL = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[0]]];
        writer.arguments = @[@"write", domainString, notificationString];
        [writer launchAndReturnError:NULL];
        [writer waitUntilExit];
        BOOL updated = NO;
        for (int attempt = 0; attempt < 30 && !updated; attempt++) {
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);
            updated = readEnabled(domain);
        }
        CFPreferencesSetAppValue(CFSTR("enabled"), NULL, domain);
        CFPreferencesAppSynchronize(domain);
        OmniKitStopObservingPreferences();
        if (writer.terminationStatus != 0 || !updated) {
            NSLog(@"FAIL: preferences did not refresh after notification");
            return 1;
        }
        NSLog(@"PASS: preferences refreshed after notification");
    }
    return 0;
}
