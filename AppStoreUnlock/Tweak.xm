#import <Foundation/Foundation.h>
#import <rootless.h>
#import <os/log.h>
#import <notify.h>

static NSString *const OmniKitReportedOSVersion = @"18.3.0";
static NSString *const OmniKitStoreEnabledNotification = @"com.nurssssky.omnikit.store-enabled";
static NSString *const OmniKitInstallerEnabledNotification = @"com.nurssssky.omnikit.installer-enabled";

static NSDictionary *preferences(void) {
    NSString *path = ROOT_PATH_NS(@"/var/mobile/Library/Preferences/com.nurssssky.omnikit.plist");
    return [NSDictionary dictionaryWithContentsOfFile:path] ?: @{};
}

static BOOL mainEnabled(NSDictionary *values) {
    id value = values[@"enabled"];
    return !value || [value boolValue];
}

static BOOL storeEnabledFromPreferences(NSDictionary *values) {
    id value = values[@"appStoreUnlockEnabled"];
    return mainEnabled(values) && [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}

static BOOL installerEnabledFromPreferences(NSDictionary *values) {
    id value = values[@"minimumOSInstallBypassEnabled"];
    // Keep existing installations working after upgrade. Once the new toggle
    // is saved, it becomes independent from the App Store request rewrite.
    BOOL enabled = [value respondsToSelector:@selector(boolValue)]
        ? [value boolValue]
        : storeEnabledFromPreferences(values);
    return mainEnabled(values) && enabled;
}

static int storeStateToken = NOTIFY_TOKEN_INVALID;
static int installerStateToken = NOTIFY_TOKEN_INVALID;
static void publishStates(void) {
    NSDictionary *values = preferences();
    if (storeStateToken != NOTIFY_TOKEN_INVALID) {
        notify_set_state(storeStateToken, storeEnabledFromPreferences(values) ? 1 : 0);
    }
    if (installerStateToken != NOTIFY_TOKEN_INVALID) {
        notify_set_state(installerStateToken, installerEnabledFromPreferences(values) ? 1 : 0);
    }
}

%ctor {
    // appstored can read the rootless preference file and is the sole state
    // publisher. AppStore is sandboxed and must only consume the shared state.
    if (![NSProcessInfo.processInfo.processName isEqualToString:@"appstored"]) return;
    notify_register_check(OmniKitStoreEnabledNotification.UTF8String, &storeStateToken);
    notify_register_check(OmniKitInstallerEnabledNotification.UTF8String, &installerStateToken);
    static dispatch_queue_t stateQueue;
    static dispatch_source_t stateTimer;
    stateQueue = dispatch_queue_create("com.nurssssky.omnikit.state", DISPATCH_QUEUE_SERIAL);
    static int preferencesToken = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch("com.nurssssky.omnikit/preferences.changed", &preferencesToken,
                             stateQueue, ^(int token) { publishStates(); });
    dispatch_async(stateQueue, ^{ publishStates(); });
    // Recover if preferences changed without a Darwin notification.
    stateTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, stateQueue);
    dispatch_source_set_timer(stateTimer, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC),
                              5 * NSEC_PER_SEC, NSEC_PER_SEC);
    dispatch_source_set_event_handler(stateTimer, ^{ publishStates(); });
    dispatch_resume(stateTimer);
}

static BOOL appStoreRequestsEnabled(void) {
    static int token = NOTIFY_TOKEN_INVALID;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        notify_register_check(OmniKitStoreEnabledNotification.UTF8String, &token);
    });
    uint64_t state = 0;
    return token != NOTIFY_TOKEN_INVALID && notify_get_state(token, &state) == NOTIFY_STATUS_OK && state == 1;
}

static BOOL isAppleHTTPSURL(NSURL *url) {
    if (![url.scheme.lowercaseString isEqualToString:@"https"]) return NO;
    NSString *host = url.host.lowercaseString;
    NSString *path = url.path;
    return ([host hasSuffix:@"-buy.itunes.apple.com"] &&
            [path isEqualToString:@"/WebObjects/MZBuy.woa/wa/buyProduct"]) ||
           ([host isEqualToString:@"su.itunes.apple.com"] &&
            [path isEqualToString:@"/WebObjects/MZSoftwareUpdate.woa/wa/viewSoftwareUpdates"]);
}

static NSString *rewrittenUserAgent(NSString *value) {
    if (![value isKindOfClass:NSString.class] || value.length == 0) return value;
    NSMutableString *result = [value mutableCopy];
    NSArray<NSString *> *patterns = @[
        @"(?i)(iPadOS/|iOS/|iOS[ \\t]+)([0-9]+(?:\\.[0-9]+){1,2})",
        @"(?i)(CPU OS[ \\t]+|OS/)([0-9]+(?:[._][0-9]+){1,2})"
    ];
    for (NSString *pattern in patterns) {
        NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
        NSArray<NSTextCheckingResult *> *matches = [expression matchesInString:result options:0 range:NSMakeRange(0, result.length)];
        for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
            if (match.numberOfRanges < 3) continue;
            NSString *prefix = [result substringWithRange:[match rangeAtIndex:1]];
            NSString *oldVersion = [result substringWithRange:[match rangeAtIndex:2]];
            NSString *separator = [oldVersion containsString:@"_"] ? @"_" : @".";
            NSString *version = [separator isEqualToString:@"_"] ? @"18_3_0" : OmniKitReportedOSVersion;
            [result replaceCharactersInRange:match.range withString:[prefix stringByAppendingString:version]];
        }
    }
    if (![result isEqualToString:value]) {
        os_log(OS_LOG_DEFAULT, "OmniKit App Store Unlock: Apple request header OS version rewritten");
    }
    return result;
}

static NSString *rewrittenHeaderValue(NSString *value, NSString *field) {
    if ([field caseInsensitiveCompare:@"User-Agent"] == NSOrderedSame) return rewrittenUserAgent(value);
    return value;
}

static void rewriteRequestHeaders(NSMutableURLRequest *request) {
    if (!isAppleHTTPSURL(request.URL)) return;
    NSDictionary<NSString *, NSString *> *headers = request.allHTTPHeaderFields;
    for (NSString *field in headers) {
        NSString *value = headers[field];
        NSString *updated = rewrittenHeaderValue(value, field);
        if (updated && ![updated isEqualToString:value]) [request setValue:updated forHTTPHeaderField:field];
    }
}

%hook NSMutableURLRequest
- (void)setURL:(NSURL *)url {
    NSURL *updatedURL = url;
    %orig(updatedURL);
    if (appStoreRequestsEnabled() && isAppleHTTPSURL(updatedURL)) {
        rewriteRequestHeaders(self);
    }
}

- (void)setValue:(NSString *)value forHTTPHeaderField:(NSString *)field {
    if (appStoreRequestsEnabled() && value && isAppleHTTPSURL(self.URL)) {
        value = rewrittenHeaderValue(value, field);
    }
    %orig(value, field);
}

- (void)addValue:(NSString *)value forHTTPHeaderField:(NSString *)field {
    if (appStoreRequestsEnabled() && value && isAppleHTTPSURL(self.URL)) {
        value = rewrittenHeaderValue(value, field);
    }
    %orig(value, field);
}

- (void)setAllHTTPHeaderFields:(NSDictionary *)headers {
    if (!appStoreRequestsEnabled() || !isAppleHTTPSURL(self.URL) || ![headers isKindOfClass:NSDictionary.class]) {
        %orig(headers);
        return;
    }
    NSMutableDictionary *updated = [headers mutableCopy];
    for (id field in updated.allKeys) {
        id value = updated[field];
        if ([field isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) {
            NSString *replacement = rewrittenHeaderValue(value, field);
            if (replacement) updated[field] = replacement;
        }
    }
    %orig(updated);
}
%end
