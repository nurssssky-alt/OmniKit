#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
/* Also test whether the same names resolve through the UIKit.framework handle
   (the two-level provider Claude's import names) versus libswiftUIKit. */
int main(void) {
    void *ui = dlopen("/System/Library/Frameworks/UIKit.framework/UIKit", RTLD_LAZY);
    void *ov = dlopen("/usr/lib/swift/libswiftUIKit.dylib", RTLD_LAZY);
    printf("UIKit handle=%p overlay handle=%p\n", ui, ov);
    const char *sample[] = {
        "$s10Foundation9IndexPathV5UIKitE3rowSivg",
        "$s5UIKit13UIContentViewMp",
        "$s5UIKit15UIPointerShapeO12verticalBeamyAC12CoreGraphics7CGFloatV_tcACmFWC",
    };
    for (int i = 0; i < 3; i++) {
        void *a = ui ? dlsym(ui, sample[i]) : NULL;
        void *b = ov ? dlsym(ov, sample[i]) : NULL;
        void *g = dlsym(RTLD_DEFAULT, sample[i]);
        printf("%s ui=%d overlay=%d global=%d\n", sample[i], a != NULL, b != NULL, g != NULL);
    }
    return 0;
}
