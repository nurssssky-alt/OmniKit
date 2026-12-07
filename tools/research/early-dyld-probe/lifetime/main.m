#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <unistd.h>

@interface OmniKitExecutionIdentity : NSObject
- (BOOL)isEmbeddedApplication;
- (NSString *)embeddedApplicationIdentifier;
@end
@implementation OmniKitExecutionIdentity
- (BOOL)isEmbeddedApplication { return NO; }
- (NSString *)embeddedApplicationIdentifier { return @"example.omnikit.fixture"; }
@end
@interface FBProcessExecutionContext : NSObject
@property (nonatomic, strong) OmniKitExecutionIdentity *identity;
@property (nonatomic, copy) NSDictionary *environment;
@end
@implementation FBProcessExecutionContext
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 3) return 2;
        Method method = class_getInstanceMethod(FBProcessExecutionContext.class, @selector(setEnvironment:));
        IMP original = method_getImplementation(method);
        void *handle = dlopen(argv[1], RTLD_NOW);
        if (!handle) { fprintf(stderr, "dlopen failed: %s\n", dlerror()); return 3; }
        IMP hooked = method_getImplementation(method);
        if (hooked == original) { fprintf(stderr, "hook not installed\n"); return 4; }
        FBProcessExecutionContext *context = [FBProcessExecutionContext new];
        context.identity = [OmniKitExecutionIdentity new];
        context.environment = @{@"before": @YES};
        BOOL restore = strcmp(argv[2], "restore") == 0 || strcmp(argv[2], "restore-unlink") == 0;
        BOOL removeImage = strcmp(argv[2], "restore-unlink") == 0 || strcmp(argv[2], "unrestored-unlink") == 0;
        if (restore) {
            method_setImplementation(method, original);
            void (*stop)(void) = dlsym(handle, "OmniKitStopObservingPreferences");
            if (!stop) return 5;
            stop();
        }
        if (dlclose(handle) != 0) return 6;
        if (removeImage && unlink(argv[1]) != 0) { perror("unlink test image"); return 8; }
        Dl_info info = {0};
        printf("hook-mapped-after-close=%d\n", dladdr((void *)hooked, &info) != 0);
        fflush(stdout);
        context.environment = @{@"after": @YES};
        if (![context.environment[@"after"] boolValue]) return 7;
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.nurssssky.omnikit/preferences.changed"), NULL, NULL, true);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.2, false);
        puts("PASS: disposable process survived");
    }
}
