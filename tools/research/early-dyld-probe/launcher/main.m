#import <Foundation/Foundation.h>
#import <dlfcn.h>

@interface RBSProcessIdentity : NSObject
+ (instancetype)identityForEmbeddedApplicationIdentifier:(NSString *)identifier;
@end
@interface RBSLaunchContext : NSObject
+ (instancetype)contextWithIdentity:(RBSProcessIdentity *)identity;
- (void)setEnvironment:(NSDictionary *)environment;
@end
@interface RBSLaunchRequest : NSObject
- (instancetype)initWithContext:(RBSLaunchContext *)context;
- (BOOL)execute:(id *)process error:(NSError **)error;
@end

int main(void) {
    @autoreleasepool {
        void *library = dlopen("/System/Library/PrivateFrameworks/RunningBoardServices.framework/RunningBoardServices", RTLD_NOW);
        if (!library) { fprintf(stderr, "RunningBoardServices unavailable: %s\n", dlerror()); return 1; }
        Class identityClass = NSClassFromString(@"RBSProcessIdentity");
        Class contextClass = NSClassFromString(@"RBSLaunchContext");
        Class requestClass = NSClassFromString(@"RBSLaunchRequest");
        if (!identityClass || !contextClass || !requestClass) { fprintf(stderr, "RunningBoard classes unavailable\n"); return 1; }
        RBSProcessIdentity *identity = [identityClass identityForEmbeddedApplicationIdentifier:@"com.nurssssky.omnikit.guiprobe"];
        RBSLaunchContext *context = [contextClass contextWithIdentity:identity];
        [context setEnvironment:@{@"DYLD_FRAMEWORK_PATH": @"/var/jb/tmp/omnikit-dyld-probe"}];
        RBSLaunchRequest *request = [[requestClass alloc] initWithContext:context];
        NSError *error = nil;
        id process = nil;
        BOOL success = [request execute:&process error:&error];
        if (!success) { fprintf(stderr, "Launch failed: %s (%ld): %s\n", error.domain.UTF8String ?: "unknown", (long)error.code, error.localizedDescription.UTF8String ?: "unknown"); return 1; }
        puts("Launch request accepted");
        return 0;
    }
}
