# Synchronization symbol-name fixture

Run `./tools/research/synchronization-probe/test-names.sh` with Xcode and the iPhoneOS SDK. The script builds a temporary arm64 dylib and compares its exported names with the strong Synchronization imports recorded for Claude's main executable.

The fixture emits all eight recorded names with Swift 6.3.3 and the iPhoneOS 26.5 SDK. Its types have no working atomic or mutex operations. Exported names do not prove compatible metadata, memory layout, alignment, calling conventions or behavior. The compiler emits an incompatible-sysroot warning. This fixture is for static research only and must not be loaded into applications or included in the tweak.

The separate `test-load-device.sh` uses a standalone test process to call `dlopen` on the fixture. On iPadOS 16.7.16 it returned successfully. This confirms only that the fixture's own strong dependencies could be loaded in that process; it does not exercise any exported type or show that another app can use it.

`test-layout-host.sh` compares size, stride and alignment of `_Cell<Int>`, `_Cell<UInt8>`, `Mutex<Int>` and `Mutex<UInt8>` with the native Synchronization module on the host. On the tested x86_64 macOS 26.5 host they matched. An independently compiled arm64 fixture client printed the same values on iPadOS 16.7.16. The device run used the iOS 26.5 SDK and emitted an incompatible-sysroot warning. This checks only four layouts; no native iOS 18 comparison, value semantics, locking behavior or application binding is established.
