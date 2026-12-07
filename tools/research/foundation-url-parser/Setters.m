#import "Setters.h"
NSURLComponents *OmniComponents(NSString *scheme, NSString *user, NSString *password, NSString *host, NSNumber *port, NSString *path, NSString *query, NSString *fragment) {
    @try {
        NSURLComponents *result = [NSURLComponents new];
        result.scheme = scheme;
        result.percentEncodedHost = host;
        result.percentEncodedUser = user;
        result.percentEncodedPassword = password;
        if (port) result.port = port;
        result.percentEncodedPath = path;
        result.percentEncodedQuery = query;
        result.percentEncodedFragment = fragment;
        return result;
    } @catch (NSException *exception) {
        return nil;
    }
}
