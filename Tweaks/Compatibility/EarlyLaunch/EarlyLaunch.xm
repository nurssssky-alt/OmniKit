#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "EarlyLaunchPolicy.h"
#import "EarlyLaunchPreferences.h"
#import "SwiftDarwinSelection.h"
#import "ClaudeCompatibilitySelection.h"

@interface OmniKitExecutionIdentity : NSObject
- (BOOL)isEmbeddedApplication;
- (NSString *)embeddedApplicationIdentifier;
@end
@interface FBProcessExecutionContext : NSObject
- (OmniKitExecutionIdentity *)identity;
- (void)setEnvironment:(NSDictionary *)environment;
@end

%group EarlyLaunch
%hook FBProcessExecutionContext
- (void)setEnvironment:(NSDictionary *)environment {
    OmniKitExecutionIdentity *identity = self.identity;
    if (!identity || ![identity respondsToSelector:@selector(isEmbeddedApplication)] ||
        ![identity respondsToSelector:@selector(embeddedApplicationIdentifier)] || !identity.isEmbeddedApplication) {
        %orig(environment);
        return;
    }
    CFStringRef domain = CFSTR("com.nurssssky.omnikit");
    id enabled = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("earlyLaunchEnabled"), domain));
    if (!enabled || CFGetTypeID((__bridge CFTypeRef)enabled) != CFBooleanGetTypeID() || ![enabled boolValue]) {
        %orig(environment);
        return;
    }
    id globalEnabled = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("enabled"), domain));
    if (globalEnabled && CFGetTypeID((__bridge CFTypeRef)globalEnabled) == CFBooleanGetTypeID() && ![globalEnabled boolValue]) {
        %orig(environment);
        return;
    }
    id applications = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("earlyLaunchLibraries"), domain));
    NSString *identifier = identity.embeddedApplicationIdentifier;
    id selection = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("earlyLaunchApplications"), domain));
    NSArray *automatic = OmniKitSwiftDarwinLibraries(selection, identifier, OmniKitSystemLibraryMissing);
    NSArray *claudeAdapters = OmniKitClaudeCompatibilityLibraries(selection, identifier, OmniKitSystemLibraryMissing);
    if (claudeAdapters.count) automatic = [automatic arrayByAddingObjectsFromArray:claudeAdapters];
    if (automatic.count) {
        NSMutableDictionary *combined = [applications isKindOfClass:NSDictionary.class] ? [applications mutableCopy] : [NSMutableDictionary dictionary];
        id configured = combined[identifier];
        combined[identifier] = [configured isKindOfClass:NSArray.class] ? [configured arrayByAddingObjectsFromArray:automatic] : automatic;
        applications = combined;
    }
    NSDictionary *updated = OmniKitEarlyLaunchEnvironment(environment, enabled, applications, identifier);
    %orig(updated);
}
%end
%end

%ctor {
    Class cls = NSClassFromString(@"FBProcessExecutionContext");
    if (cls && [cls instancesRespondToSelector:@selector(identity)] &&
        [cls instancesRespondToSelector:@selector(setEnvironment:)]) {
        OmniKitObservePreferences(CFSTR("com.nurssssky.omnikit"), CFSTR("com.nurssssky.omnikit/preferences.changed"));
        %init(EarlyLaunch);
    }
}
