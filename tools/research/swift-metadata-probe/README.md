# Swift metadata probe

This experiment forwards `swift_getTypeByMangledNameInContext2` to the older runtime entry point on arm64. Swift's [runtime definitions](https://github.com/swiftlang/swift/blob/main/include/swift/Runtime/RuntimeFunctions.def) list matching argument shapes. Its newer entry points use signed descriptors, so the experiment explicitly rejects arm64e. It is not packaged into OmniKit.

Build with `make -C tools/research/swift-metadata-probe`. Copy the two resulting files from `/tmp/omnikit-swift-metadata-probe` to a rootless temporary device directory and run `client` as mobile with that directory in `DYLD_LIBRARY_PATH`.

On iPadOS 16.7.16, the explicitly linked owned client passed comparisons for Int, String, Bool, Array<Int>, Dictionary<String, Int>, Optional<Int>, and an invalid name, all with null context and generic argument pointers. The device's libswiftCore exported the older function and not the newer one. This does not establish correct handling of generic argument pointers, contextual or symbolic references, SwiftUI, actual App Store binaries, or arm64e. In particular, linking an owned client directly to this adapter does not prove that dyld will bind existing apps' two-level references to it.

A separate owned Swift client passed a contextual lookup of the first generic parameter of `MetadataProbe<Int>`. Its two-level bind table targets the experimental adapter for the new entry point and libswiftCore for the old one. The fixture reads Swift metadata layout directly and covers only this one descriptor and argument. The compiler emitted warnings about direct references to reserved runtime symbols and an incompatible sysroot; this is a research probe, not evidence that arbitrary generic contexts or production apps are supported.
