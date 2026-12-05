#import <Foundation/Foundation.h>
#import <notify.h>
#import <os/log.h>

@interface MIBundle : NSObject
- (BOOL)isApplicableToCurrentOSVersionWithError:(NSError **)error;
@end

static BOOL enabled(void) {
    static int token = NOTIFY_TOKEN_INVALID;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        notify_register_check("com.nurssssky.omnikit.installer-enabled", &token);
    });
    uint64_t state = 0;
    return token != NOTIFY_TOKEN_INVALID && notify_get_state(token, &state) == NOTIFY_STATUS_OK && state == 1;
}

%hook MIBundle
- (BOOL)isApplicableToCurrentOSVersionWithError:(NSError **)error {
    if (!enabled()) return %orig(error);

    NSError *originalError = nil;
    BOOL applicable = %orig(&originalError);
    if (!applicable && [originalError.domain isEqualToString:@"MIInstallerErrorDomain"] && originalError.code == 9) {
        os_log(OS_LOG_DEFAULT, "OmniKit Installer: allowed minimum OS check");
        if (error) *error = nil;
        return YES;
    }
    if (error && originalError) *error = originalError;
    return applicable;
}
%end
