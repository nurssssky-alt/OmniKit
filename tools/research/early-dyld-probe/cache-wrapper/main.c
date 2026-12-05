#include <compression.h>
#include <stdio.h>
int omnikit_cache_probe(void);
int main(void) {
    size_t scratch = compression_decode_scratch_buffer_size(COMPRESSION_LZ4);
    int v = omnikit_cache_probe();
    printf("cache wrapper probe: %d %zu\n", v, scratch);
    return v == 73 ? 0 : 1;
}
