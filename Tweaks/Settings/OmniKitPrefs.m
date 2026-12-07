#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <spawn.h>
#import <sys/wait.h>
#import <errno.h>
#import <os/log.h>
#import <rootless.h>
extern char **environ;

// Theos SDKs do not always ship headers for the private Preferences framework.
@interface PSSpecifier : NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(NSInteger)cell edit:(Class)edit;
- (void)setProperty:(id)value forKey:(NSString *)key;
@end
@interface PSListController : UIViewController
- (void)reloadSpecifiers;
- (void)setSpecifiers:(NSArray *)specifiers;
@end
#if OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH
@interface PSTableCell : UITableViewCell
+ (NSInteger)cellTypeFromString:(NSString *)name;
@end
#endif

enum { PSGroupCell = 0, PSTitleValueCell = 4, PSSwitchCell = 6 };
static NSString *const Domain = @"com.nurssssky.omnikit";
static NSString *L(NSString *key) {
    return [[NSBundle bundleForClass:NSClassFromString(@"OmniKitRootListController")] localizedStringForKey:key value:key table:nil];
}

@interface OmniKitRootListController : PSListController
@property (nonatomic, strong) NSArray *omniSpecifiers;
@end
@implementation OmniKitRootListController
- (NSArray *)specifiers {
    if (self.omniSpecifiers) return self.omniSpecifiers;
    NSMutableArray *items = [NSMutableArray array];
    void (^group)(NSString *, NSString *) = ^(NSString *title, NSString *footer) {
        PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:title target:self set:NULL get:NULL detail:Nil cell:PSGroupCell edit:Nil];
        if (footer) [s setProperty:footer forKey:@"footerText"];
        [items addObject:s];
    };
    void (^value)(NSString *, SEL) = ^(NSString *title, SEL getter) {
        PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:title target:self set:NULL get:getter detail:Nil cell:PSTitleValueCell edit:Nil];
        [items addObject:s];
    };
    group(@"OmniKit", L(@"INTRO"));
    [items addObject:[PSSpecifier preferenceSpecifierNamed:L(@"ENABLE") target:self set:@selector(setEnabled:specifier:) get:@selector(enabled:) detail:Nil cell:PSSwitchCell edit:Nil]];
    group(L(@"STORE_GROUP"), L(@"STORE_FOOTER"));
    [items addObject:[PSSpecifier preferenceSpecifierNamed:L(@"STORE_ENABLE") target:self set:@selector(setStoreEnabled:specifier:) get:@selector(storeEnabled:) detail:Nil cell:PSSwitchCell edit:Nil]];
    group(L(@"INSTALLER_GROUP"), L(@"INSTALLER_FOOTER"));
    [items addObject:[PSSpecifier preferenceSpecifierNamed:L(@"INSTALLER_ENABLE") target:self set:@selector(setInstallerBypassEnabled:specifier:) get:@selector(installerBypassEnabled:) detail:Nil cell:PSSwitchCell edit:Nil]];
#if OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH
    group(L(@"COMPATIBILITY_GROUP"), L(@"COMPATIBILITY_FOOTER"));
    [items addObject:[PSSpecifier preferenceSpecifierNamed:L(@"COMPATIBILITY_ENABLE") target:self set:@selector(setEarlyLaunchEnabled:specifier:) get:@selector(earlyLaunchEnabled:) detail:Nil cell:PSSwitchCell edit:Nil]];
    Class tableCell = NSClassFromString(@"PSTableCell");
    if ([tableCell respondsToSelector:@selector(cellTypeFromString:)]) {
        NSInteger textCell = [tableCell cellTypeFromString:@"PSEditTextCell"];
        PSSpecifier *apps = [PSSpecifier preferenceSpecifierNamed:L(@"COMPATIBILITY_APPS") target:self set:@selector(setEarlyLaunchApplications:specifier:) get:@selector(earlyLaunchApplications:) detail:Nil cell:textCell edit:Nil];
        [apps setProperty:@"com.example.app" forKey:@"placeholder"];
        [items addObject:apps];
    }
#endif
    group(L(@"DIAGNOSTICS"), L(@"DIAGNOSTICS_FOOTER"));
    value(L(@"IOS_VERSION"), @selector(systemVersion:));
    value(L(@"PANEL_STATUS"), @selector(panelStatus:));
    group(L(@"ABOUT"), L(@"ABOUT_FOOTER"));
    value(L(@"VERSION"), @selector(projectVersion:));
    self.omniSpecifiers = items;
    [super setSpecifiers:items];
    return self.omniSpecifiers;
}
- (void)viewDidLoad { [super viewDidLoad]; self.title = @"OmniKit"; }
#if OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH
- (id)earlyLaunchEnabled:(PSSpecifier *)specifier {
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("earlyLaunchEnabled"), (__bridge CFStringRef)Domain);
    return value ? CFBridgingRelease(value) : @NO;
}
- (void)setEarlyLaunchEnabled:(id)value specifier:(PSSpecifier *)specifier {
    CFPreferencesSetAppValue(CFSTR("earlyLaunchEnabled"), (__bridge CFPropertyListRef)value, (__bridge CFStringRef)Domain);
    if (CFPreferencesAppSynchronize((__bridge CFStringRef)Domain)) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, NULL, true);
    }
}
- (id)earlyLaunchApplications:(PSSpecifier *)specifier {
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
    id value = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("earlyLaunchApplications"), (__bridge CFStringRef)Domain));
    return [value isKindOfClass:NSString.class] ? value : @"";
}
- (void)setEarlyLaunchApplications:(id)value specifier:(PSSpecifier *)specifier {
    if (![value isKindOfClass:NSString.class]) return;
    CFPreferencesSetAppValue(CFSTR("earlyLaunchApplications"), (__bridge CFStringRef)value, (__bridge CFStringRef)Domain);
    if (CFPreferencesAppSynchronize((__bridge CFStringRef)Domain)) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, NULL, true);
    }
}
#endif
- (id)enabled:(PSSpecifier *)specifier {
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("enabled"), (__bridge CFStringRef)Domain);
    return value ? CFBridgingRelease(value) : @YES;
}
- (void)setEnabled:(id)value specifier:(PSSpecifier *)specifier {
    CFPreferencesSetAppValue(CFSTR("enabled"), (__bridge CFPropertyListRef)value, (__bridge CFStringRef)Domain);
    if (CFPreferencesAppSynchronize((__bridge CFStringRef)Domain)) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, NULL, true);
    }
}
- (id)storeEnabled:(PSSpecifier *)specifier {
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("appStoreUnlockEnabled"), (__bridge CFStringRef)Domain);
    return value ? CFBridgingRelease(value) : @NO;
}
- (void)setStoreEnabled:(id)value specifier:(PSSpecifier *)specifier {
    CFPreferencesSetAppValue(CFSTR("appStoreUnlockEnabled"), (__bridge CFPropertyListRef)value, (__bridge CFStringRef)Domain);
    if (CFPreferencesAppSynchronize((__bridge CFStringRef)Domain)) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, NULL, true);
        if ([value boolValue]) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                // appstored is launchd-managed and may be demand-started. A
                // killall can leave it stopped, so ask launchd to restart it.
                const char *path = ROOT_PATH("/usr/bin/launchctl");
                char *const args[] = {(char *)path, "kickstart", "-k", "user/foreground/com.apple.appstored", NULL};
                pid_t pid;
                int spawnError = posix_spawn(&pid, path, NULL, NULL, args, environ);
                if (spawnError != 0) {
                    os_log_error(OS_LOG_DEFAULT, "OmniKit could not start appstored restart (posix_spawn error %{public}d)", spawnError);
                    return;
                }
                int status = 0;
                while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
                if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
                    os_log_error(OS_LOG_DEFAULT, "OmniKit appstored restart failed (wait status %{public}d)", status);
                } else {
                    os_log(OS_LOG_DEFAULT, "OmniKit restarted appstored after enabling App Store Unlock");
                }
            });
        }
    }
}
- (id)installerBypassEnabled:(PSSpecifier *)specifier {
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("minimumOSInstallBypassEnabled"), (__bridge CFStringRef)Domain);
    if (value) return CFBridgingRelease(value);
    // Existing installs used the App Store switch to gate the installer
    // exception. Preserve that enabled state on first upgrade.
    return [self storeEnabled:specifier];
}
- (void)setInstallerBypassEnabled:(id)value specifier:(PSSpecifier *)specifier {
    CFPreferencesSetAppValue(CFSTR("minimumOSInstallBypassEnabled"), (__bridge CFPropertyListRef)value, (__bridge CFStringRef)Domain);
    if (CFPreferencesAppSynchronize((__bridge CFStringRef)Domain)) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, NULL, true);
    }
}
- (id)noModules:(PSSpecifier *)specifier { return L(@"NOT_AVAILABLE"); }
- (id)systemVersion:(PSSpecifier *)specifier { return UIDevice.currentDevice.systemVersion; }
- (id)panelStatus:(PSSpecifier *)specifier { return L(@"LOADED"); }
- (id)projectVersion:(PSSpecifier *)specifier { return [[NSBundle bundleForClass:self.class] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"—"; }
@end
