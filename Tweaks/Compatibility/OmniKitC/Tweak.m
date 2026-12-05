#import <Orion/Orion.h>
#import <CoreFoundation/CoreFoundation.h>
#import <stdatomic.h>
#import "Tweak.h"

static atomic_bool enabled = ATOMIC_VAR_INIT(true);
static void reloadPreferences(void) {
    CFStringRef domain = CFSTR("com.nurssssky.omnikit");
    CFPreferencesAppSynchronize(domain);
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("enabled"), domain);
    bool result = true;
    if (value && CFGetTypeID(value) == CFBooleanGetTypeID()) result = CFBooleanGetValue(value);
    if (value) CFRelease(value);
    atomic_store(&enabled, result);
}
bool OmniKitIsEnabled(void) { return atomic_load(&enabled); }
static void preferencesChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) { reloadPreferences(); }

__attribute__((constructor)) static void init(void) {
    reloadPreferences();
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, preferencesChanged, CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    orion_init();
}
