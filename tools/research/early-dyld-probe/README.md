# Early dyld probes

These are self-contained research programs, not OmniKit's compatibility implementation. `./test-device.sh` builds an iOS command and framework and checks both missing-framework and replacement-framework behavior as user mobile on the configured jailbroken iPad. It writes only to `/var/jb/tmp/omnikit-dyld-probe`. `make gui` builds the separate UIKit fixture; a manual Frida app-spawn experiment showed its delegate ran with a supplied framework path, but no ordinary home-screen launch mechanism is implemented here.

The `symbol` directory models an application referencing a newer function absent from an old library. On iPadOS 16.7.16, injecting another dylib and requesting a flat namespace did not resolve that two-level reference. It is not a test of every possible replacement mechanism.

`wrapper/test-device.sh` demonstrates an ordinary dylib wrapper that adds one symbol while re-exporting another. `foundation-wrapper/test-device.sh` exercises the same idea against Foundation's shared-cache identity; on the tested iPad, the original cached Foundation remains the symbol provider. Neither experiment patches system files or changes global launch settings.

`foundation-wrapper/test-versioned-device.sh` tests a Foundation-named fixture with a high version using `DYLD_VERSIONED_FRAMEWORK_PATH`. On the tested iPad, its marker still fails to resolve and the provider is reported as `<no uuid> unknown`; this does not establish the underlying dyld cause.

`symbol/test-constructor-device.sh` checks constructor timing with a positive control: a test inserted dylib writes a marker when the import graph is valid, but the marker is absent when dyld reports the test's missing strong symbol.

`symbol/test-insert-image-device.sh` adds a signed client with a required missing Symbols-framework install name. On the iPad, the unmodified launch fails; putting a same-ID test dylib directly in `DYLD_INSERT_LIBRARIES` makes its marker import resolve. `symbol/test-multi-insert-device.sh` repeats this with two missing required IDs (`Symbols.framework/Symbols` and `libswift_errno`) supplied as two direct entries; the latter re-exports the existing Darwin implementation and the client calls its Swift errno getter. This validates direct preloading for these owned CLI controls only.

The companion `tools/research/swift-darwin-reexports/test-reexport-insert-device.sh` distinguishes a direct preloaded adapter from an injected carrier that depends on the adapter. Direct insertion works; the carrier-only case still fails to load the executable's required `libswift_errno` dependency. This matches the earlier observation that constructors run after dependency binding and is relevant to ElleKit's later `dlopen` tweak stage. Neither control changes launchd's environment or establishes normal home-screen behavior.
