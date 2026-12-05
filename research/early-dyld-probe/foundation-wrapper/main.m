#import <Foundation/Foundation.h>
int omnikit_foundation_probe(void);
int main(void) {
    @autoreleasepool {
        Class known = NSClassFromString(@"NSString");
        int v = omnikit_foundation_probe();
        printf("foundation wrapper probe: %d %d\n", v, known != Nil);
        return v == 73 && known != Nil ? 0 : 1;
    }
}
