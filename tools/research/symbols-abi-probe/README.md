# Symbols ABI name fixture

Research only. This deliberately minimal fixture reproduces the names of 16 Symbols imports recorded in the installed Sora binary. It does not implement Apple Symbols behavior and must not be used as a replacement framework. Symbol-name coverage alone does not establish ABI or functional compatibility.

Run `./test-build.sh` on the Mac with Xcode, the existing iOS 16.5 Theos SDK, `swiftc` and `nm`. Override `SDK` if the SDK is installed elsewhere. The test only compares symbol names and does not run code on the iPad.
