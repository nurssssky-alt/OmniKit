# Early launch library injection

The normal package excludes this experimental component after a SpringBoard SIGBUS occurred shortly after a temporary native-hook test. Its exact cause is unconfirmed. Keep it out of device builds until the failure has been diagnosed and stability established. Developers may compile it explicitly with `OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH=1` for isolated tests.

This experimental SpringBoard hook is disabled by default. It sets `DYLD_INSERT_LIBRARIES` only for an explicitly configured embedded application. It preserves existing entries and accepts existing files under `/var/jb/Library/OmniKit/` only. The global OmniKit switch also disables it.

The Settings bundle exposes an opt-in switch and a comma-separated list of app bundle IDs. For those apps, OmniKit selects packaged Swift Darwin adapters only if their system counterparts are absent from both the dyld cache and the filesystem. When Claude is explicitly selected, it also adds packaged `Symbols`, Observation and Synchronization adapters whose system images are absent. If the cache lookup is unavailable, no automatic adapter is selected. The preferences domain also accepts an `earlyLaunchLibraries` dictionary mapping exact bundle identifiers to explicit library paths. No apps are selected by default. The hook relies on private FrontBoard interfaces and has not yet been validated in SpringBoard as an installed tweak.

The Swift 5.8 Synchronization fallback preserves nominal metadata and modeled layouts for copyable values, but does not encode Swift 6 noncopyable constraints. `Symbols` only covers observed imported names and does not implement the iOS 18 rendering behavior. These libraries may advance dyld image/symbol lookup; they are not evidence of working APIs or a successful Claude launch. The SwiftCore `__StaticArrayStorage` blocker remains unresolved.

This mechanism cannot by itself satisfy a missing symbol bound to a different system library. It does not modify app binaries, signatures, or system libraries. Run `tests/early-launch/test-policy.sh` for the host policy checks.

`tests/early-launch/test-hook-device.sh packages/<package>.deb` exercises the packaged native hook in a disposable iPad process with test classes, including disabled, selected app, other app and global switch cases. It does not load the hook into SpringBoard or test a normal app launch.

On iPadOS 16.7.16 a temporary native hook in SpringBoard launched the owned GUI fixture and loaded its test image. SpringBoard later restarted; launchd reports its previous exit as SIGBUS. The cause and its relationship to the test are not established. The temporary SpringBoard injection test was removed pending investigation. Do not infer installed-tweak stability, physical icon launch, or third-party app compatibility from that experiment.

The path policy resolves symlinks and accepts only regular files whose resolved path stays under the resolved library directory. The check is not atomic with the later dyld load; it does not protect against files or symlinks being changed between validation and use. The policy test covers an outside symlink, an inside symlink and a FIFO on macOS and iPadOS 16.7.16.
