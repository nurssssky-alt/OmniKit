# SwiftCore experiments

`Tweaks/Compatibility/SwiftCore/Metadata` holds the shared Swift metadata adapter. The root Makefile adds it to the opt-in libraries build only when `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and early launch is disabled.

The static array module needs both that flag and `OMNIKIT_EXPERIMENTAL_STATIC_ARRAYS=1`, and the Makefile rejects it with early launch or without the libraries build. Its staged library comes from `build-static-arrays.sh` and is limited to explicitly linked test clients built with the Linux Swift 5.8 release and Theos iOS 16.5 SDK.

Evidence remains arm64 only and limited to the verified iPad6,4 on iPadOS 16.7.16. See the [static array probe](../../../tools/research/static-array-probe/README.md) and the [metadata probe](../../../tools/research/swift-metadata-probe/README.md).
