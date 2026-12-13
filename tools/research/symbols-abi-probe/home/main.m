#import <UIKit/UIKit.h>
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>

// Fixed bundled clients, in the order ../test-sdk-device.sh exercises them.
// Each entry names one client and the exact stdout lines it must print.
// `effects` must additionally reproduce native.txt byte for byte.
// There is no external input and no option beyond these constants.
static NSArray<NSDictionary *> *clientSpecs(void) {
    return @[
        @{@"name": @"effects",
          @"reference": @YES,
          @"lines": @[@"PASS: effects client"]},
        @{@"name": @"transition",
          @"lines": @[@"PASS: native SwiftUI identity and opacity for automatic, replace and magic"]},
        @{@"name": @"arrays",
          @"lines": @[@"PASS: String Int object empty and copy-on-write bridge cases"]},
        @{@"name": @"stress",
          @"lines": @[@"PASS: native conditional and unconditional NSArray bridges",
                      @"PASS: concurrent reads, copies, slices, round trips and object lifetime"]},
        @{@"name": @"combined",
          @"lines": @[@"PASS: static array, Symbols and SwiftUI together"]},
    ];
}

// Exact, unrepeated success text; written without a trailing newline.
static NSString *const successText = @"PASS · effects transition arrays stress combined";

static NSString *resultPath(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"OmniSymbols-result.txt"];
}

// Spawn one client from the bundle with the bundled framework search path and
// return its stdout only when it exited normally with status zero. stderr is
// left alone; only stdout is compared.
static NSData *launchClient(NSString *path, NSString *root, NSString **failure) {
    NSString *setting = [@"DYLD_FRAMEWORK_PATH=" stringByAppendingString:root];
    char *args[] = {(char *)path.fileSystemRepresentation, NULL};
    char *env[] = {(char *)setting.UTF8String, NULL};
    NSPipe *out = [NSPipe pipe];
    posix_spawn_file_actions_t actions;
    int error = posix_spawn_file_actions_init(&actions);
    if (error) {
        *failure = [NSString stringWithFormat:@"File action setup failed (%d)", error];
        return nil;
    }
    error = posix_spawn_file_actions_adddup2(&actions, out.fileHandleForWriting.fileDescriptor, STDOUT_FILENO);
    pid_t pid = 0;
    if (!error) error = posix_spawn(&pid, args[0], &actions, NULL, args, env);
    posix_spawn_file_actions_destroy(&actions);
    [out.fileHandleForWriting closeFile];
    if (error) {
        *failure = [NSString stringWithFormat:@"Launch failed (%d)", error];
        return nil;
    }
    NSData *output = [out.fileHandleForReading readDataToEndOfFile] ?: [NSData data];
    int status = 0;
    pid_t result;
    do { result = waitpid(pid, &status, 0); } while (result == -1 && errno == EINTR);
    if (result != pid) {
        *failure = @"Missing exit status";
        return nil;
    }
    if (!WIFEXITED(status) || WEXITSTATUS(status)) {
        *failure = [NSString stringWithFormat:@"Client stopped (%d)", status];
        return nil;
    }
    return output;
}

// Compare one client's stdout with its fixed expectations. Returns a failure
// description, or nil when the client passed.
static NSString *validateClient(NSDictionary *spec, NSData *output, NSString *root) {
    if ([spec[@"reference"] boolValue]) {
        NSData *expected = [NSData dataWithContentsOfFile:
                            [root stringByAppendingPathComponent:@"native.txt"]];
        if (!expected.length) return @"Missing reference";
        if (![expected isEqualToData:output]) return @"Output mismatch";
    }
    NSString *text = [[NSString alloc] initWithData:output encoding:NSUTF8StringEncoding];
    if (!text) return @"Output is not UTF-8";
    NSSet<NSString *> *lines = [NSSet setWithArray:[text componentsSeparatedByString:@"\n"]];
    for (NSString *line in spec[@"lines"]) {
        if (![lines containsObject:line]) {
            return [@"Missing: " stringByAppendingString:line];
        }
    }
    return nil;
}

// Run every client sequentially. `progress` gets one line per client. Returns
// YES only when all five exited normally with their required stdout.
static BOOL runAll(void (^progress)(NSString *line)) {
    NSString *root = NSBundle.mainBundle.bundlePath;
    [NSFileManager.defaultManager removeItemAtPath:resultPath() error:nil];
    BOOL all = YES;
    for (NSDictionary *spec in clientSpecs()) {
        NSString *name = spec[@"name"];
        NSString *failure = nil;
        NSData *output = launchClient([root stringByAppendingPathComponent:name], root, &failure);
        if (!failure) failure = validateClient(spec, output, root);
        if (failure) all = NO;
        progress(failure ? [NSString stringWithFormat:@"%@: %@", name, failure]
                         : [NSString stringWithFormat:@"%@: PASS", name]);
    }
    if (all) {
        [successText writeToFile:resultPath() atomically:YES
                        encoding:NSUTF8StringEncoding error:nil];
    }
    return all;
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
    self.label.textColor = UIColor.labelColor;
    self.label.text = @"OmniKit Symbols\nTesting…";
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL all = runAll(^(NSString *line) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [lines addObject:line];
                self.label.text = [@"OmniKit Symbols\n"
                    stringByAppendingString:[lines componentsJoinedByString:@"\n"]];
            });
        });
        dispatch_async(dispatch_get_main_queue(), ^{
            self.running = NO;
            if (all) {
                self.label.text = [@"OmniKit Symbols\n"
                    stringByAppendingString:[lines componentsJoinedByString:@"\n"]];
                self.label.text = [self.label.text stringByAppendingFormat:@"\n\n%@", successText];
            } else {
                self.label.text = [self.label.text stringByAppendingString:@"\n\nFAIL"];
            }
            self.label.textColor = all ? UIColor.systemGreenColor : UIColor.systemRedColor;
            NSLog(@"OmniSymbols active result %@", all ? successText : @"FAIL");
        });
    });
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(Runner.class)); }
}
