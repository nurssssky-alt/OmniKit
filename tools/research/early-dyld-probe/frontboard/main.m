#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
@interface FBSSystemService : NSObject
+ (instancetype)sharedService;
- (mach_port_t)createClientPort;
- (void)cleanupClientPort:(mach_port_t)port;
- (void)openApplication:(NSString *)identifier options:(NSDictionary *)options clientPort:(mach_port_t)port withResult:(void (^)(NSError *))result;
@end
int main(void) { @autoreleasepool {
 void *framework = dlopen("/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices", RTLD_NOW);
 if (!framework) { puts("framework unavailable"); return 1; }
 NSString * __unsafe_unretained *debugKey = (NSString * __unsafe_unretained *)dlsym(framework, "FBSOpenApplicationOptionKeyDebuggingOptions");
 NSString * __unsafe_unretained *envKey = (NSString * __unsafe_unretained *)dlsym(framework, "FBSDebugOptionKeyEnvironment");
 if (!debugKey || !envKey || !*debugKey || !*envKey) { puts("keys unavailable"); return 1; }
 NSDictionary *options = @{*debugKey: @{*envKey: @{ @"DYLD_FRAMEWORK_PATH": @"/var/jb/tmp/omnikit-gui-test" }}};
 FBSSystemService *service = [NSClassFromString(@"FBSSystemService") sharedService];
 mach_port_t port = [service createClientPort];
 dispatch_semaphore_t done = dispatch_semaphore_create(0);
 [service openApplication:@"com.nurssssky.omnikit.guiprobe" options:options clientPort:port withResult:^(NSError *error) {
   if (error) printf("result %s %ld %s\n", error.domain.UTF8String, (long)error.code, error.localizedDescription.UTF8String); else puts("result accepted");
   dispatch_semaphore_signal(done);
 }];
 if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 8*NSEC_PER_SEC))) { puts("callback timeout"); return 2; }
 [service cleanupClientPort:port];
 return 0;
} }
