# Early launch library injection

This experimental SpringBoard hook is disabled by default. It sets `DYLD_INSERT_LIBRARIES` only for an explicitly configured embedded application. It preserves existing entries and accepts existing files under `/var/jb/Library/OmniKit/` only. The global OmniKit switch also disables it.

The `com.nurssssky.omnikit` preferences domain accepts an `earlyLaunchEnabled` boolean and an `earlyLaunchLibraries` dictionary mapping exact bundle identifiers to arrays of absolute library paths. The packaged Swift Darwin adapters can be selected using their absolute paths; no app mappings are supplied by default. The hook relies on private FrontBoard interfaces and has not yet been validated in SpringBoard as an installed tweak.

This mechanism cannot by itself satisfy a missing symbol bound to a different system library. It does not modify app binaries, signatures, or system libraries. Run `tests/early-launch/test-policy.sh` for the host policy checks.

`tests/early-launch/test-hook-device.sh packages/<package>.deb` exercises the packaged native hook in a disposable iPad process with test classes, including disabled, selected app, other app and global switch cases. It does not load the hook into SpringBoard or test a normal app launch.

On iPadOS 16.7.16, `tests/early-launch/test-springboard-device.py` also loaded the built hook temporarily into SpringBoard and launched the owned GUI fixture through `uiopen`. The fixture loaded its required test image; the original method was restored after the test. The injected test dylib remains mapped until SpringBoard exits. This test overrides the two early-launch preferences in SpringBoard only and does not establish that the package is installed, that physical icon taps work, or that a third-party app can launch.
