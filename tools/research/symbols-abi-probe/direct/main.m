#import <UIKit/UIKit.h>
#import <stdint.h>
#import <unistd.h>

// Directly linked OmniKit entry points. No dlopen, no spawn.
extern bool OmniKitIsEnabled(void);
extern int32_t OmniKitDirectCheck(void);

// Coverage this client exercises through OmniKitDirectCheck().
// See Contract.swift for the in-process assertions.
#ifdef OD_SDK_CLIENTS
extern int ODarrays(int, char **);
extern int ODstress(int, char **);

static int32_t ODCheckClients(void)
{
    static dispatch_once_t once;
    static int32_t result;
    dispatch_once(&once, ^{
        char name[] = "OmniDirect";
        char *args[] = {name, NULL};
        if (ODarrays(1, args) != 0) {
            result = -101;
        } else if (ODstress(1, args) != 0) {
            result = -102;
        }
    });
    return result;
}
#endif
static NSString * const ODSymbolsCoverage = @"Symbols: 27 variable-color combinations";
static NSString * const ODSwiftUICoverage = @"SwiftUI: 3 transitions (automatic, replace, magic)";
static NSString * const ODDirectResultFileName = @"OmniDirect-result.txt";

static NSString *ODResultPath(void)
{
    return [NSTemporaryDirectory() stringByAppendingPathComponent:ODDirectResultFileName];
}

static BOOL ODWriteResult(NSString *text, NSError **error)
{
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil) {
        return NO;
    }
    return [data writeToFile:ODResultPath() options:NSDataWritingAtomic error:error];
}

@interface ODDirectViewController : UIViewController
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *detailsLabel;
@property (nonatomic, strong) UILabel *writeLabel;
@property (nonatomic, assign) BOOL built;
@end

@implementation ODDirectViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self buildInterfaceIfNeeded];
}

- (void)buildInterfaceIfNeeded
{
    if (self.built) {
        return;
    }
    self.built = YES;

    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UILabel *title = [self labelWithText:@"OmniDirect"
                                    font:[UIFont preferredFontForTextStyle:UIFontTextStyleLargeTitle]];
    title.adjustsFontForContentSizeCategory = YES;

    self.statusLabel = [self labelWithText:@"—"
                                      font:[UIFont monospacedSystemFontOfSize:64.0 weight:UIFontWeightBold]];

    self.detailsLabel = [self labelWithText:@"" font:[UIFont monospacedSystemFontOfSize:15.0 weight:UIFontWeightRegular]];
    self.detailsLabel.numberOfLines = 0;

    self.writeLabel = [self labelWithText:@"" font:[UIFont monospacedSystemFontOfSize:13.0 weight:UIFontWeightRegular]];
    self.writeLabel.numberOfLines = 0;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, self.statusLabel, self.detailsLabel, self.writeLabel
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 16.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:24.0],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-24.0],
        [stack.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:32.0],
    ]];
}

// Called on every activation by the app delegate.
- (void)refresh
{
    [self buildInterfaceIfNeeded];

    BOOL enabled = OmniKitIsEnabled();
    int32_t code = enabled ? OmniKitDirectCheck() : -1;
#ifdef OD_SDK_CLIENTS
    if (code == 0) {
        code = ODCheckClients();
    }
#endif
    BOOL checkOK = enabled && code == 0;

    NSString *fileText;
    if (checkOK) {
        fileText = [NSString stringWithFormat:@"PASS pid=%d", getpid()];
#ifdef OD_SDK_CLIENTS
        fileText = [fileText stringByAppendingString:@" clients=arrays,stress"];
#endif
    } else if (!enabled) {
        fileText = [NSString stringWithFormat:@"FAIL code=%d", -1];
    } else {
        fileText = [NSString stringWithFormat:@"FAIL code=%d", code];
    }

    NSError *writeError = nil;
    BOOL wrote = ODWriteResult(fileText, &writeError);

    [self presentEnabled:enabled code:code checkOK:checkOK wrote:wrote writeError:writeError fileText:fileText];
}

- (void)presentEnabled:(BOOL)enabled
                  code:(int32_t)code
               checkOK:(BOOL)checkOK
                 wrote:(BOOL)wrote
            writeError:(NSError *)writeError
              fileText:(NSString *)fileText
{
    if (!enabled) {
        self.statusLabel.text = @"DISABLED";
        self.statusLabel.textColor = [UIColor systemOrangeColor];
    } else if (checkOK && wrote) {
        self.statusLabel.text = @"PASS";
        self.statusLabel.textColor = [UIColor systemGreenColor];
    } else {
        self.statusLabel.text = @"FAIL";
        self.statusLabel.textColor = [UIColor systemRedColor];
    }

    NSMutableString *details = [NSMutableString string];
    [details appendFormat:@"enabled: %@\n", enabled ? @"yes" : @"no"];
    [details appendFormat:@"pid: %d\n", getpid()];
    [details appendFormat:@"check: %@\n", enabled ? [NSString stringWithFormat:@"%d", code] : @"skipped"];
    [details appendString:ODSymbolsCoverage];
    [details appendString:@"\n"];
    [details appendString:ODSwiftUICoverage];

    if (!enabled) {
        [details appendString:@"\n\nDisabled: OmniKit reports it is off,"];
        [details appendString:@"\nso no success result is written."];
    } else if (!checkOK) {
        [details appendString:@"\n\nCheck failed, so no success result is written."];
    }

    self.detailsLabel.text = details;

    if (wrote) {
        self.writeLabel.text = [NSString stringWithFormat:@"result file: %@", fileText];
        self.writeLabel.textColor = [UIColor secondaryLabelColor];
    } else {
        self.writeLabel.text = [NSString stringWithFormat:@"result file: FAIL write error (%@)",
                                writeError.localizedDescription ?: @"unknown"];
        self.writeLabel.textColor = [UIColor systemRedColor];
    }
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = font;
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = [UIColor labelColor];
    return label;
}

@end

@interface ODAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation ODAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary<UIApplicationLaunchOptionsKey, id> *)launchOptions
{
    (void)application;
    (void)launchOptions;

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[ODDirectViewController alloc] initWithNibName:nil bundle:nil];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidBecomeActive:(UIApplication *)application
{
    (void)application;

    UIViewController *root = self.window.rootViewController;
    if ([root isKindOfClass:[ODDirectViewController class]]) {
        [(ODDirectViewController *)root refresh];
    }
}

@end

int main(int argc, char *argv[])
{
    NSString *principal = NSStringFromClass([ODAppDelegate class]);
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, principal);
    }
}
