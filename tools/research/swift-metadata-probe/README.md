# Swift metadata probe

This experiment forwards `swift_getTypeByMangledNameInContext2` to the older runtime entry point on arm64. Swift's [runtime definitions](https://github.com/swiftlang/swift/blob/main/include/swift/Runtime/RuntimeFunctions.def) list matching argument shapes. Its newer entry points use signed descriptors, so the experiment explicitly rejects arm64e. It is not packaged into OmniKit.

Build with `make -C tools/research/swift-metadata-probe`. Copy the two resulting files from `/tmp/omnikit-swift-metadata-probe` to a rootless temporary device directory and run `client` as mobile with that directory in `DYLD_LIBRARY_PATH`.

On iPadOS 16.7.16, the explicitly linked owned client passed comparisons for Int, String, Bool, Array<Int>, Dictionary<String, Int>, Optional<Int>, and an invalid name, all with null context and generic argument pointers. The device's libswiftCore exported the older function and not the newer one. This does not establish correct handling of generic argument pointers, contextual or symbolic references, SwiftUI, actual App Store binaries, or arm64e. In particular, linking an owned client directly to this adapter does not prove that dyld will bind existing apps' two-level references to it.

A separate owned Swift client passed a contextual lookup of the first generic parameter of `MetadataProbe<Int>`. Its two-level bind table targets the experimental adapter for the new entry point and libswiftCore for the old one. The fixture reads Swift metadata layout directly and covers only this one descriptor and argument. The compiler emitted warnings about direct references to reserved runtime symbols and an incompatible sysroot; this is a research probe, not evidence that arbitrary generic contexts or production apps are supported.

`test-system-bind-device.sh` builds a separate owned client against the current iPhoneOS SDK, with its import of the new entry point bound specifically to `/usr/lib/swift/libswiftCore.dylib`. On iPadOS 16.7.16, both the baseline and an invocation directly inserting this adapter failed in dyld with the new symbol missing from libswiftCore. The earlier explicit-adapter test therefore cannot establish a fix for a normal two-level system-library import. This result is limited to the tested arm64 device, client and insertion route; the script reports either successful launch or the observed unresolved-symbol failure.

Setting `DYLD_FORCE_FLAT_NAMESPACE=1` along with the direct insertion produced the same unresolved-symbol failure for this client on the same device. The device's launch policy and this individual outcome do not establish the behavior of every dyld version or launch route.

The adapter also provides the metadata-state variant through the older corresponding function. The Synchronization probe's owned concurrent client links both definitions directly and completed its counter test on the iPad. This does not resolve existing apps' system-library imports or establish general behavior for metadata states and signed descriptors.

`test-opaque-device.sh` builds an owned library with an opaque protocol-conforming return value and a separate client. The baseline bind table requires `swift_getOpaqueTypeConformance2`; a build with the arm64 experimental adapter directly linked successfully invoked the protocol method on iPadOS 16.7.16. This covers one conformance and does not resolve imports in existing binaries or establish arm64e pointer-authentication behavior. The iOS SDK compilation emitted incompatible-sysroot warnings.

The probe also checks an opaque generic wrapper instantiated with an integer array, a string and an empty array. All passed on the same device. These cases exercise a generic parameter and a Collection conformance, but do not cover all opaque descriptors or witness-table layouts.

The system-binding test runs the client as mobile, the normal application user. On this device `su` returned zero even when the child aborted in dyld, so the script classifies that failure by the specific dyld message and requires the complete assertion message for success. A zero status alone is not evidence that the client ran.
