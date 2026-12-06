# Synchronization symbol-name fixture

Run `./tools/research/synchronization-probe/test-names.sh` with Xcode and the iPhoneOS SDK. The script builds a temporary arm64 dylib and compares its exported names with the strong Synchronization imports recorded for Claude's main executable.

The fixture emits all eight recorded names with Swift 6.3.3 and the iPhoneOS 26.5 SDK. Its types have no working atomic or mutex operations. Exported names do not prove compatible metadata, memory layout, alignment, calling conventions or behavior. The compiler emits an incompatible-sysroot warning. This fixture is for static research only and must not be loaded into applications or included in the tweak.
