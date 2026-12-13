#import <UIKit/UIKit.h>
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>

// This runner has exactly one bundled client, with no external input.
static NSString *runEffects(void) {
    NSString *root = NSBundle.mainBundle.bundlePath;
    NSString *path = [root stringByAppendingPathComponent:@"effects"];
    NSData *expected = [NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:@"native.txt"]];
    if (!expected.length) return @"Missing reference";
    NSString *setting = [@"DYLD_FRAMEWORK_PATH=" stringByAppendingString:root];
    char *args[] = {(char *)path.fileSystemRepresentation, NULL};
    char *env[] = {(char *)setting.UTF8String, NULL};
    NSPipe *out = [NSPipe pipe];
    posix_spawn_file_actions_t actions;
    int error = posix_spawn_file_actions_init(&actions);
    if (error) return @"File action setup failed";
    error = posix_spawn_file_actions_adddup2(&actions, out.fileHandleForWriting.fileDescriptor, STDOUT_FILENO);
    pid_t pid;
    if (!error) error = posix_spawn(&pid, args[0], &actions, NULL, args, env);
    posix_spawn_file_actions_destroy(&actions);
    [out.fileHandleForWriting closeFile];
    if (error) return [NSString stringWithFormat:@"Launch failed (%d)", error];
    NSData *output = [out.fileHandleForReading readDataToEndOfFile];
    int status;
    pid_t result;
    do { result = waitpid(pid, &status, 0); } while (result == -1 && errno == EINTR);
    if (result != pid) return @"Missing exit status";
    if (!WIFEXITED(status) || WEXITSTATUS(status))
        return [NSString stringWithFormat:@"Client stopped (%d)", status];
    if (![expected isEqualToData:output]) return @"Output mismatch";
    return [NSString stringWithFormat:@"PASS · %lu bytes matched", (unsigned long)output.length];
}

@interface Runner : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@property(nonatomic, strong) UILabel *label;
@property(nonatomic) BOOL running;
@end

@implementation Runner
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *screen = [UIViewController new];
    self.window.rootViewController = screen;
    screen.view.backgroundColor = UIColor.systemBackgroundColor;
    self.label = [[UILabel alloc] initWithFrame:screen.view.bounds];
    self.label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.label.textAlignment = NSTextAlignmentCenter;
    self.label.numberOfLines = 0;
    self.label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle1];
    [screen.view addSubview:self.label];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    if (self.running) return;
    self.running = YES;
    self.label.text = @"OmniKit Symbols\nTesting…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *result = runEffects();
        dispatch_async(dispatch_get_main_queue(), ^{
            self.running = NO;
            self.label.text = [@"OmniKit Symbols\n" stringByAppendingString:result];
            self.label.textColor = [result hasPrefix:@"PASS"] ? UIColor.systemGreenColor : UIColor.systemRedColor;
            NSLog(@"OmniSymbols active result %@", result);
            [result writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"OmniSymbols-result.txt"]
                     atomically:YES encoding:NSUTF8StringEncoding error:nil];
        });
    });
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(Runner.class)); }
}
