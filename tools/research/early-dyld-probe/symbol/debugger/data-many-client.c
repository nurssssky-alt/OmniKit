#include <stdio.h>
#include <stddef.h>
extern const unsigned long omnikit_data;
int omnikit_legacy(void);

enum { reference_count = 2605 };
__attribute__((used)) const unsigned long * const references[reference_count] = {
    [0 ... reference_count - 1] = &omnikit_data
};

int main(void) {
    const unsigned long *first = references[0];
    for (size_t i = 0; i < reference_count; ++i) {
        if (references[i] != first || *references[i] != 73) return 1;
    }
    if (omnikit_legacy() != 1) return 1;
    printf("data references: %d legacy: 1\n", reference_count);
    return 0;
}
