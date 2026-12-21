# Claude 2026-12-21: SIGTRAP in swift_slowAlloc from swift_conformsToProtocol

After the SwiftUI LazyState/Bindable carrier fix (`9fd9cbf`), rerunning the
launchpatch chain on iPad6,4 / iPadOS 16.7.16 (same command as
`claude-swiftui-extras-2026-12-20.md`) gives a new crash class:

```
Claude-2026-12-21-171829.ips.forced-by-frida
EXC_BREAKPOINT SIGTRAP, faulting thread 1 (com.apple.root.user-initiated-qos)
  0 libswiftCore+0x38b4fc swift_slowAlloc.cold.1      <- trap ("Could not allocate memory")
  1 libswiftCore+0x2f32e0 swift_slowAlloc
  2 libswiftCore+0x2fe0e8 swift::MetadataAllocator::Allocate
  3 libswiftCore+0x307604 swift::_getWitnessTable(...)
  4 libswiftCore+0x3295d0 TargetProtocolConformanceDescriptor<InProcess>::getWitnessTable
  5 libswiftCore+0x32c160 swift_conformsToProtocolMaybeInstantiateSuperclasses
  6 libswiftCore+0x32b20c swift_conformsToProtocolMaybeInstantiateSuperclasses
  7 libswiftCore+0x32a58c swift_conformsToProtocol
  8 Claude+0x4bf28
  9..510 libdispatch.dylib+0x64780 _dispatch_client_callout   (repeated ~500x)
```

Reading of the trace:

- A Claude GCD block calls `swift_conformsToProtocol`; the runtime tries to
  **instantiate a protocol conformance's witness table** (`_getWitnessTable`
  through `MetadataAllocator::Allocate`) and the allocator gives up
  (`swift_slowAlloc.cold.1` trap).
- Frames 9..510 are all the same `_dispatch_client_callout` address. That
  pattern (no interleaving runtime frames) means the backtrace below a point is
  the unwinder repeating one frame, not a real 500-deep block recursion; the
  earlier "511-deep callout recursion" note in
  `claude-swiftui-extras-2026-12-20.md` should be read as an unwind artifact.
- The preceding 2026-12-20 failure on the main thread was
  `swift_getAssociatedTypeWitnessSlowImpl -> swift::fatalError` from real
  SwiftUI (`SwiftUI+0x24700`), i.e. Swift 6 SwiftUI protocol conformance
  lookups that the iOS 16.7 Swift runtime cannot satisfy.

Older duplicate-class warnings are still printed on stderr:

```
objc: Class _TtCs20__StaticArrayStorage is implemented in both libCore.dylib and .../OmniKit/libOmniKitStaticArrays.dylib
objc: Class _TtCV11Observation20ObservationRegistrar23ValueObservationStorage is implemented in both obs-real.dylib and ...
```

They are benign so far (the runtime picks one), but should be cleaned up: the
inserted packaged adapters duplicate classes already exported by the carriers.

## Status

- dyld, `libobjc` map_images, `+initialize`, SnowBoard bundle loading and GCD
  threads all run.
- `libCore` carrier has real bodies for the metadata entry points,
  `swift_conformsToProtocol2`, `swift_getOpaqueTypeConformance2`,
  `swift_getOpaqueTypeMetadata2`, extended function-type metadata, typed-throw
  hook, 12 Array AnyObject specializations, Never Codable witnesses,
  `__StaticArrayStorageCN`, `String._validate`.
- Remaining failures are Swift 6 SwiftUI protocol/associated-type conformance
  lookups inside the real `libswiftCore` and witness-table allocation traps.
