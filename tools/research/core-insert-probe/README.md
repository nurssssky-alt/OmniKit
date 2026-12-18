# LibswiftCore identity experiment

Question: can the system-bound client (one whose Mach-O import names only
`/usr/lib/swift/libswiftCore.dylib`) be served by an extra image that uses the
same install name, instead of the two-level override mechanisms that the
`tools/research/binding-gate` matrix already ruled out?

On 2026-12-18 an arm64 dylib was built (staging output was `/tmp/core-insert`,
reproducible with `build.sh` plus the SwiftCore static storage object from
`Tweaks/Compatibility/SwiftCore/build-static-arrays.sh`):

- install name `/usr/lib/swift/libswiftCore.dylib`;
- exports only the six symbols from `SwiftCore/Metadata/exports.txt` (five
  metadata entry points) and `SwiftCore/exports.txt` (`__StaticArrayStorageCN`);
- built from `Tweaks/Compatibility/SwiftCore/Metadata/SwiftMetadata.c` and the
  static storage object.

Loading it with `DYLD_INSERT_LIBRARIES` into the binding-gate `client-system`
(iPadOS 16.7.16) produced:

```
dyld: Symbol not found: _$sBOWV
  Referenced from: .../libswiftCore-insert.dylib
  Expected in:     .../libswiftCore-insert.dylib
```

The inserted image took the name of system Core, so dyld required every
SwiftCore symbol that image itself references to be defined in it. It
references 24 of them (`_$sBOWV`, `_swift_allocObject`,
`__ContiguousArrayStorageBase` metadata, the old-style entry points, and more)
and `LC_REEXPORT_DYLIB` of the system stub did not satisfy them in the
inserted namespace. The client's own import resolved; the inserted image was
the one that failed.

Conclusion: this last variant of the P0 question also fails. A drop-in image
naming itself like system Core would have to provide the complete SwiftCore ABI
surface, and the earlier full shared-cache experiment already failed while
reserving about 2.3 GiB of virtual address space. `client-system` stays a
control: system-bound `libswiftCore` imports cannot be served by an overlay
image on this setup; the supported route remains building the client against
the provider (variant B of the binding gate).

Temporary device files under `/var/jb/tmp/omnikit-core-insert` were removed.
