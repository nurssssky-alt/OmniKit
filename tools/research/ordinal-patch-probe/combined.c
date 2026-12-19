/* \
 * Research-only carrier used by test-claude-device.sh to check whether an
 * inserted image that shares an existing dependency's install name can answer
 * a patched import ordinal. It exports only the static array storage class
 * metadata alias; the real Observation library is re-exported through the
 * linker, so the combined image is a loader-mechanism probe, not a
 * compatibility implementation.
 */
const unsigned long omnikit_static_storage_metadata_stub = 0;
__asm__(".globl _$ss20__StaticArrayStorageCN\n"
        ".no_dead_strip _$ss20__StaticArrayStorageCN\n"
        "_$ss20__StaticArrayStorageCN = _omnikit_static_storage_metadata_stub\n");
