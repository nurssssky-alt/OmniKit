# Early launch library injection

This experimental SpringBoard hook is disabled by default. It sets `DYLD_INSERT_LIBRARIES` only for an explicitly configured embedded application. It preserves existing entries and accepts existing files under `/var/jb/Library/OmniKit/` only. The global OmniKit switch also disables it.

The `com.nurssssky.omnikit` preferences domain accepts an `earlyLaunchEnabled` boolean and an `earlyLaunchLibraries` dictionary mapping exact bundle identifiers to arrays of absolute library paths. The packaged Swift Darwin adapters can be selected using their absolute paths; no app mappings are supplied by default. The hook relies on private FrontBoard interfaces and has not yet been validated as a packaged tweak on a device.

This mechanism cannot by itself satisfy a missing symbol bound to a different system library. It does not modify app binaries, signatures, or system libraries. Run `tests/early-launch/test-policy.sh` for the host policy checks.
