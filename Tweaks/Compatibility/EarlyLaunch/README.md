# Early launch library injection

This experimental SpringBoard hook is disabled by default. It sets `DYLD_INSERT_LIBRARIES` only for an explicitly configured embedded application. It preserves existing entries and accepts existing files under `/var/jb/Library/OmniKit/` only. The global OmniKit switch also disables it.

The Settings bundle exposes an opt-in switch and a comma-separated list of app bundle IDs. For those apps, OmniKit selects the packaged Swift Darwin adapters only if their system counterparts are absent from both the dyld cache and the filesystem. If the cache lookup is unavailable, no automatic adapter is selected. The preferences domain also accepts an `earlyLaunchLibraries` dictionary mapping exact bundle identifiers to explicit library paths. No apps are selected by default. The hook relies on private FrontBoard interfaces and has not yet been validated in SpringBoard as an installed tweak.

This mechanism cannot by itself satisfy a missing symbol bound to a different system library. It does not modify app binaries, signatures, or system libraries. Run `tests/early-launch/test-policy.sh` for the host policy checks.

`tests/early-launch/test-hook-device.sh packages/<package>.deb` exercises the packaged native hook in a disposable iPad process with test classes, including disabled, selected app, other app and global switch cases. It does not load the hook into SpringBoard or test a normal app launch.

On iPadOS 16.7.16 a temporary native hook in SpringBoard launched the owned GUI fixture and loaded its test image. SpringBoard later restarted; launchd reports its previous exit as SIGBUS. The cause and its relationship to the test are not established. The temporary SpringBoard injection test was removed pending investigation. Do not infer installed-tweak stability, physical icon launch, or third-party app compatibility from that experiment.
