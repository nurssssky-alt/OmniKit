#include <unicode/uidna.h>
#include <pthread.h>
#include <stdint.h>

static pthread_once_t once = PTHREAD_ONCE_INIT;
static UIDNA *transcoder;
static void init_idna(void) {
    UErrorCode status = U_ZERO_ERROR;
    transcoder = uidna_openUTS46(UIDNA_CHECK_BIDI | UIDNA_CHECK_CONTEXTJ | UIDNA_NONTRANSITIONAL_TO_ASCII | UIDNA_NONTRANSITIONAL_TO_UNICODE, &status);
    if (U_FAILURE(status)) transcoder = NULL;
}
__attribute__((swiftcall)) int32_t omnikit_idna(const char *input, int32_t length, char *output, int32_t capacity, int32_t encode) {
    if (length <= 0 || length > 2048 || capacity < 1 || pthread_once(&once, init_idna) != 0 || !transcoder) return -1;
    UIDNAInfo info = UIDNA_INFO_INITIALIZER;
    UErrorCode status = U_ZERO_ERROR;
    int32_t count = encode ? uidna_nameToASCII_UTF8(transcoder, input, length, output, capacity, &info, &status)
                           : uidna_nameToUnicodeUTF8(transcoder, input, length, output, capacity, &info, &status);
    uint32_t allowed = encode ? 0 : (UIDNA_ERROR_EMPTY_LABEL | UIDNA_ERROR_LABEL_TOO_LONG | UIDNA_ERROR_DOMAIN_NAME_TOO_LONG | UIDNA_ERROR_LEADING_HYPHEN | UIDNA_ERROR_TRAILING_HYPHEN | UIDNA_ERROR_HYPHEN_3_4);
    if (U_FAILURE(status) || (info.errors & ~allowed) || count <= 0 || count > capacity) return -1;
    return count;
}
