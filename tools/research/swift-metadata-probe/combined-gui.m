#import <UIKit/UIKit.h>
#include <stdlib.h>
int metadata_probe_main(void);
int omnikit_probe_value(void);
@interface ProbeDelegate : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
@end
@implementation ProbeDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    if (omnikit_probe_value() != 73 || metadata_probe_main() != 0) abort();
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
