# Runtime function entries missing from iOS 16.7 System `libswiftCore`

Experimental C library and device probe for the two `libswiftCore` runtime
entry points that
[docs/research/claude-requirements.json](../../../docs/research/claude-requirements.json)
lists under `SwiftCore.RuntimeFunctions` and that iOS 16.7's system Swift
runtime does not export:

- `swift_willThrowTypedImpl`
- `swift_getExtendedFunctionTypeMetadata`

## What the probe answers

**Can a small C library provide both as exact-ABI forwards so a Swift 6 binary
imports them from `@rpath/libOmniKitRuntimeFunctions.dylib` instead of failing
to launch, and does the iOS 16.7 system runtime accept the forwarded calls?**

Answer: **yes.** On iPad6,4 / iPadOS 16.7.16 the device verifier links both
imports to `libOmniKitRuntimeFunctions.dylib` and passes all four checks.

## Source layout

- `runtime.c` — the two entry points.
- `build.sh` — compiles with the Theos Linux toolchain (`clang`, `ld64.lld`,
  `ldid`) and links `libOmniKitRuntimeFunctions.dylib` against the SDK's
  `libswiftCore.tbd`. It asserts the dylib exports exactly the two new names.
- `exports.txt` — the exact export set.
- `errtype.swift` — a concrete `enum E: Error` compiled as module `RfErr` to
  supply the type metadata and `Swift.Error` conformance witness table the
  `willThrow` check needs.
- `sdk-stub/usr/lib/swift/libswiftCore.tbd` — the SDK stub plus the two new
  names, used only to link the device client.
- `test-client.c` — the device assertions.
- `test-device.sh [ssh-host]` — compiles, links, signs, and runs the client as
  `mobile`.

## Implementation notes

### `swift_willThrowTypedImpl`

Matches Swift 6's `ErrorObjectCommon.cpp` shape:

1. Load the atomic typed-handler pointer (static, initialized `NULL`); if
   non-NULL, call it with `(value, type, errorConformance)` and return.
2. With no typed handler, forward through the untyped `_swift_willThrow` hook:
   box with `swift_allocError(type, errorConformance, value, false)`, call the
   untyped handler if it is non-NULL, then `swift_errorRelease(box)`.

`_swift_willThrow` is the untyped handler **pointer** (a data symbol), not a
function — the 16.5 SDK stub lists it, and the Swift 6 library's
`swift_willThrow` loads and calls the same pointer. The library loads it once
and skips boxing when it is NULL, so on a runtime without an untyped hook the
call is a no-op.

### `swift_getExtendedFunctionTypeMetadata`

Forward to the existing iOS 16 entry points, ignoring `extendedFlags` and
`thrownError`:

- `globalActor != NULL` → `swift_getFunctionTypeMetadataGlobalActor(flags,
  diffKind, parameters, parameterFlags, result, globalActor)`
- otherwise → `swift_getFunctionTypeMetadata(flags, diffKind, parameters,
  parameterFlags, result)`

### iOS 16 runtime caveats measured on device

- `swift_getFunctionTypeMetadata` is idempotent (repeated calls with the same
  arguments return the same pointer).
- `swift_getFunctionTypeMetadataGlobalActor` is **not** idempotent: each call
  allocates fresh function-type metadata (kind word low byte `0x02`), even with
  a NULL global actor. So `swift_getFunctionTypeMetadataGlobalActor(...,
  NULL)` never equals the plain `swift_getFunctionTypeMetadata(...)` pointer.
- Swift 6's own `swift_getExtendedFunctionTypeMetadata` always takes the
  global-actor representation, so on Swift 6
  `extended(..., NULL) == globalActor(..., NULL)` rather than `== plain`.
  This probe keeps the branch specified above (global actor iff non-NULL),
  which is why the device client asserts `extended(..., NULL) == plain` and,
  for a non-NULL actor, that the result is live function-type metadata
  (`0x302`), not pointer identity to another call.

## Build and verification

`./build.sh` needs the Theos Linux toolchain (`$HOME/.cache/omnikit-theos/
toolchain/linux/iphone`), the iPhoneOS 16.5 SDK, and the Swift 5.8 `ldid` at
`$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid`. Verified export set
(`llvm-nm -gU libOmniKitRuntimeFunctions.dylib`):

```text
0000000000004058 T _swift_getExtendedFunctionTypeMetadata
0000000000004000 T _swift_willThrowTypedImpl
```

The dylib imports only `libswiftCore`/`libSystem`; its undefined symbols are
`_swift_allocError`, `_swift_errorRelease`, `__swift_willThrow`,
`_swift_getFunctionTypeMetadata`, and `_swift_getFunctionTypeMetadataGlobalActor`.

`./test-device.sh [ssh-host]` builds `errtype.o`, compiles and links
`test-client.c` with `libOmniKitRuntimeFunctions.dylib` as a positional input
before the augmented `sdk-stub/.../libswiftCore.tbd`, signs both images, scp's
them, and runs the client as `mobile` with `LD_LIBRARY_PATH` pointing at the
remote directory. The link records the two imports against the library
(`llvm-nm -m -u client`):

```text
(undefined) external _swift_getExtendedFunctionTypeMetadata (from libOmniKitRuntimeFunctions)
(undefined) external _swift_willThrowTypedImpl (from libOmniKitRuntimeFunctions)
```

On iPad6,4 / iPadOS 16.7.16 the client prints:

```text
PASS: swift_getExtendedFunctionTypeMetadata(NULL actor) matches plain 0x1f0b2b1d8
PASS: swift_getExtendedFunctionTypeMetadata(MainActor) returns function-type metadata kind 0x302
PASS: swift_willThrowTypedImpl returns with no handler installed
PASS: runtime function probes behave
```

## Limits

- arm64, iOS 16+ only.
- The implementation is a forward, not a full Swift 6 function-type cache.
  `extendedFlags`/`thrownError` (thrown-error conformance and differentiable
  bits) are ignored, and the global-actor metadata is not deduped on iOS 16.
- The typed-handler pointer starts NULL and no installer is provided, so the
  typed-handler branch is never taken; only the untyped fallback is exercised.
- The device test uses the SDK's `swift_getTypeByMangledNameInContext` and
  MainActor's mangled-name metadata; it does not exercise a real app's import
  tables or launch path.
