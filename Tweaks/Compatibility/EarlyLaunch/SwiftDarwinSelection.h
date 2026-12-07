#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
NSArray<NSString *> *OmniKitSwiftDarwinLibraries(id selection, NSString *identifier, BOOL (*isMissing)(const char *));
BOOL OmniKitSystemLibraryMissing(const char *path);
#ifdef __cplusplus
}
#endif
