#import "EarlyLaunchPreferences.h"

static CFStringRef observedDomain;
static CFStringRef observedNotification;

static void preferencesChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    CFPreferencesAppSynchronize((CFStringRef)observer);
}

void OmniKitObservePreferences(CFStringRef domain, CFStringRef notification) {
    OmniKitStopObservingPreferences();
    observedDomain = CFRetain(domain);
    observedNotification = CFRetain(notification);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), (void *)observedDomain,
                                    preferencesChanged, observedNotification, NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFPreferencesAppSynchronize(domain);
}

void OmniKitStopObservingPreferences(void) {
    if (!observedDomain) return;
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(), (void *)observedDomain, observedNotification, NULL);
    CFRelease(observedDomain);
    CFRelease(observedNotification);
    observedDomain = NULL;
    observedNotification = NULL;
}
