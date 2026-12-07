#import <CoreFoundation/CoreFoundation.h>

#ifdef __cplusplus
extern "C" {
#endif
void OmniKitObservePreferences(CFStringRef domain, CFStringRef notification);
void OmniKitStopObservingPreferences(void);
#ifdef __cplusplus
}
#endif
