# Swift Darwin compatibility libraries

The package provides `libswift_errno.dylib`, `libswift_signal.dylib`, and `libswift_stdio.dylib` under `/var/jb/Library/OmniKit/`. Each uses the corresponding system install name and re-exports the existing `/usr/lib/swift/libswiftDarwin.dylib`. They are inert until explicitly listed in the early launch configuration for a particular application; they do not replace the device's system files.

On iPadOS 16.7.16, `tests/swift-darwin/test-packaged-device.sh packages/<package>.deb` validated a separately signed test client's calls through each actual packaged library. This covers the exercised errno, POSIX error, signal and stream interfaces, not every Swift API or a complete app launch. Check the target OS and app before enabling these adapters: they should only be supplied when the corresponding system libraries are absent.
