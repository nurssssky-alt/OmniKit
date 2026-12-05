#import <Foundation/Foundation.h>
int omnikit_foundation_probe(void);
int main(void) {
    @autoreleasepool {
        NSString *original = @"Привет 🌍";
        NSData *bytes = [original dataUsingEncoding:NSUTF8StringEncoding];
        NSString *decoded = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
        NSURLComponents *url = [NSURLComponents componentsWithString:@"https://example.com/a?x=1"];
        BOOL valid = [decoded isEqualToString:original] && [url.host isEqualToString:@"example.com"];
        int marker = omnikit_foundation_probe();
        printf("explicit adapter: %d foundation: %d\n", marker, valid);
        return marker == 73 && valid ? 0 : 1;
    }
}
