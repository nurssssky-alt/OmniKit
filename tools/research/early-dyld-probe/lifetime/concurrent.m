#import <Foundation/Foundation.h>
#import <stdatomic.h>
#import <unistd.h>

@interface OmniKitExecutionIdentity : NSObject
- (BOOL)isEmbeddedApplication;
- (NSString *)embeddedApplicationIdentifier;
@end
@implementation OmniKitExecutionIdentity
- (BOOL)isEmbeddedApplication { return YES; }
- (NSString *)embeddedApplicationIdentifier { return @"example.omnikit.concurrent"; }
@end
@interface FBProcessExecutionContext : NSObject
@property (nonatomic, strong) OmniKitExecutionIdentity *identity;
@property (atomic, copy) NSDictionary *environment;
@end
@implementation FBProcessExecutionContext
@end

int main(void) {
    @autoreleasepool {
        FBProcessExecutionContext *context = [FBProcessExecutionContext new];
        context.identity = [OmniKitExecutionIdentity new];
        __block atomic_int calls = ATOMIC_VAR_INIT(0);
        dispatch_group_t group = dispatch_group_create();
        for (int i = 0; i < 4; i++) {
            dispatch_group_async(group, dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
                for (int j = 0; j < 5000; j++) {
                    @autoreleasepool {
                        context.environment = @{@"test": @YES};
                        atomic_fetch_add(&calls, 1);
                        usleep(1000);
                    }
                }
            });
        }
        dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
        if (atomic_load(&calls) != 20000) return 1;
        puts("PASS: concurrent calls completed");
    }
}
