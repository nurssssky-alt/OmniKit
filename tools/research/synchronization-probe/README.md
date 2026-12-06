# Synchronization symbol-name fixture

Run `./tools/research/synchronization-probe/test-names.sh` with Xcode and the iPhoneOS SDK. The script builds a temporary arm64 dylib and compares its exported names with the strong Synchronization imports recorded for Claude's main executable.

The fixture emits all eight recorded names with Swift 6.3.3 and the iPhoneOS 26.5 SDK. Its types have no working atomic or mutex operations. Exported names do not prove compatible metadata, memory layout, alignment, calling conventions or behavior. The compiler emits an incompatible-sysroot warning. This fixture is for static research only and must not be loaded into applications or included in the tweak.

The separate `test-load-device.sh` uses a standalone test process to call `dlopen` on the fixture. On iPadOS 16.7.16 it returned successfully. This confirms only that the fixture's own strong dependencies could be loaded in that process; it does not exercise any exported type or show that another app can use it.

`test-layout-host.sh` compares size, stride and alignment of `_Cell<Int>`, `_Cell<UInt8>`, `Mutex<Int>` and `Mutex<UInt8>` with the native Synchronization module on the host. On the tested x86_64 macOS 26.5 host they matched. An independently compiled arm64 fixture client printed the same values on iPadOS 16.7.16. The device run used the iOS 26.5 SDK and emitted an incompatible-sysroot warning. This checks only four layouts; no native iOS 18 comparison, value semantics, locking behavior or application binding is established.

`test-concurrent-client.sh` compiles an owned iOS 18 client with the system Synchronization interface and directly links two experimental metadata forwarding functions into the client. With the name fixture provided through `DYLD_LIBRARY_PATH`, the client completed 80,000 mutex-protected increments on iPadOS 16.7.16. An earlier build without those direct definitions failed in dyld looking for `swift_getTypeByMangledNameInContext2` in libswiftCore. This test uses an intentionally modified owned client, not an unchanged app, and does not establish general ABI or atomic-operation correctness. The name fixture remains unsuitable for real applications.

The same test also throws from a locked closure, verifies the mutation remains visible, and reacquires the lock before the concurrent test. Completion therefore demonstrates lock release after that thrown error in this particular compiled client.

The test holds the mutex on another thread, verifies `withLockIfAvailable` returns nil while held, then checks that it succeeds after release. Both semaphore waits have five-second deadlines.

`test-atomic-client.sh` builds an owned client using `Atomic<Int>` for 80,000 concurrent increments and compare-exchange. The initial fixture failed to load due to missing `_Atomic64BitStorage` metadata. After adding an eight-byte aligned storage fixture, this specific client passed on iPadOS 16.7.16. Its atomic operations are compiled into the client from the system SDK. This result does not verify general atomic representations, all memory orderings, the ABI of the fixture, or unchanged apps.

The client also checks exchange and load for `Atomic<UInt32>`. Its first run reported missing `_Atomic32BitStorage` metadata; after adding a four-byte aligned research fixture, the test passed. The experiment does not validate all representations or interactions with other builds.
