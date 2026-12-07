#import <UIKit/UIKit.h>
#include <stdlib.h>
#include <errno.h>
#include <stdint.h>
extern int32_t swift_errno_value(void) __asm__("_$s6Darwin5errnos5Int32Vvg");
int metadata_probe_main(void);
extern int32_t omnikit_observation_test(void);
extern int32_t omnikit_synchronization_test(void);
extern int32_t omnikit_static_test(void);
int omnikit_probe_value(void);
@interface ProbeDelegate : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
@end
@implementation ProbeDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    NSLog(@"OMNIKIT_STAGE entry");
    errno = EDOM;
    if (omnikit_probe_value() != 73 || swift_errno_value() != EDOM || metadata_probe_main() != 0 || omnikit_observation_test() != 1) abort();
    NSLog(@"OMNIKIT_STAGE before-synchronization");
    if (omnikit_synchronization_test() != 1) abort();
    NSLog(@"OMNIKIT_STAGE after-synchronization");
    if (omnikit_static_test() != 1) abort();
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *controller = [UIViewController new];
    UILabel *label = [UILabel new];
    label.text = @"OmniKit combined probe passed";
    controller.view = label;
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    return YES;
}
@end
int main(int argc, char **argv) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(ProbeDelegate.class)); } }
