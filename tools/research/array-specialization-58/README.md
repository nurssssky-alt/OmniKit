# Array AnyObject specializations (Swift 5.8)

Experimental replacement library for the `SwiftCore.Array` symbols listed in
[docs/research/claude-requirements.json](../../../docs/research/claude-requirements.json).
iOS 16.7 / Swift 5.8's `libswiftCore.dylib` no longer contains the
`..._Ts5` AnyObject specializations that older system Snapshots call, so the
calls trap with a missing symbol. `specializations.swift` writes each special
body by hand and `build.sh` links them into `libOmniKitArraySpec58.dylib`.

## Sources

Each body is copied from the Swift 5.8 standard library implementation in the
SDK `arm64-apple-ios.swiftinterface` (Theos iPhoneOS 16.5 SDK), including its
comments. The function names carry a `58` suffix because the original
declarations are not reachable from a separate file; `@_silgen_name` supplies
the exact mangled name this library exports.

| # | Exported symbol | Source body | Approximation |
| --- | --- | --- | --- |
| 1 | `$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFyXl_Ts5` | `Array._makeUniqueAndReserveCapacityIfNotUnique` | literal |
| 2 | `$sSa16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5` | `Array._createNewBuffer` | literal |
| 3 | `$sSa37_appendElementAssumeUniqueAndCapacity_03newB0ySi_xntFyXl_Ts5` | `Array._appendElementAssumeUniqueAndCapacity(_:newElement:)` | literal |
| 4 | `$ss12_ArrayBufferV13_copyContents12initializings16IndexingIteratorVyAByxGG_SitSryxG_tFyXl_Ts5` | `_ArrayBuffer._copyContents(initializing:)` | literal |
| 5 | `$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5` | `_ArrayBuffer._getElementSlowPath(_:)` | see below |
| 6 | `$ss12_ArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5` | `_ArrayBuffer._consumeAndCreateNew(bufferIsUnique:minimumCapacity:growForAppend:)` | literal |
| 7 | `$ss15ContiguousArrayV034_makeUniqueAndReserveCapacityIfNotD0yyFyXl_Ts5` | `ContiguousArray._makeUniqueAndReserveCapacityIfNotUnique` | literal |
| 8 | `$ss15ContiguousArrayV12_endMutationyyFyXl_Ts5` | `ContiguousArray._endMutation` | literal |
| 9 | `$ss15ContiguousArrayV15reserveCapacityyySiFyXl_Ts5` | `ContiguousArray.reserveCapacity(_:)` | literal |
| 10 | `$ss15ContiguousArrayV36_reserveCapacityAssumingUniqueBuffer8oldCountySi_tFyXl_Ts5` | `ContiguousArray._reserveCapacityAssumingUniqueBuffer(oldCount:)` | literal |
| 11 | `$ss15ContiguousArrayV37_appendElementAssumeUniqueAndCapacity_03newD0ySi_xntFyXl_Ts5` | `ContiguousArray._appendElementAssumeUniqueAndCapacity(_:newElement:)` | literal |
| 12 | `$ss22_ContiguousArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5` | `_ContiguousArrayBuffer._consumeAndCreateNew(bufferIsUnique:minimumCapacity:growForAppend:)` | literal |

## Approximations

- `_ArrayBuffer._getElementSlowPath(_:)` calls `_ArrayBuffer._getElementSlowPath(_:)`
  rather than restating its 40-line body. The generic stdlib method is internal
  to `Swift`, so it is not visible from this file; the specialization's body is
  inlined by the compiler and returns the same value. The leading
  `_internalInvariant(_isClassOrObjCExistential(Element.self), ...)` is
  omitted because the stdlib builtins it spells are not accessible here.
- `ContiguousArray.reserveCapacity(_:)` and the other `Array`/`ContiguousArray`
  entry points keep their source exactly. The private helpers they call
  (`_createNewBufferAnyObjectContiguous`, `_reserveCapacityImplAnyObject`) are
  file-scope copies of the same stdlib bodies with the `AnyObject` element
  spelled out, so the compiler does not have to specialize them a second time.

## Build and verification

`./build.sh` needs the Swift 5.8 release Linux toolchain ($HOME/.cache/omnikit-theos/toolchain/linux/iphone),
the iPhoneOS 16.5 SDK and the Swift 5.8 `ldid` at
$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid. It builds `Swift.swiftmodule`
from the SDK interface through `Tweaks/Compatibility/SwiftCore/swift58_layout.py`
(same input the static array experiment uses), compiles `specializations.swift`
as a primary file of `Swift`, then links and signs the dylib.

`unhide.py` clears the `N_PEXT` bit Swift 5.8 sets on some `@_silgen_name`
definitions. Without it ld64 refuses to export those symbols with
`cannot export hidden symbol`, even when they are in `exports.txt`.

Verified on the built library:

```sh
llvm-nm -gU libOmniKitArraySpec58.dylib | grep -c "_Ts5"        # 12
llvm-objdump --macho --dylibs-used libOmniKitArraySpec58.dylib  # libswiftCore/libswiftDarwin/libSystem
```

The remaining undefined symbols are the ordinary `libswiftCore` entry points
(`swift_bridgeObjectRetain`, `swift_arrayInitWithCopy`, and friends); they
belong to `libswiftCore.dylib`, which is the one library this dylib imports
besides `libSystem`/`libswiftDarwin`.

## Device client and binding

`test-device.sh [ssh-host]` compiles `test-client.swift` with the same Swift
5.8 toolchain and SDK, links it so the twelve `..._Ts5` imports resolve to
`libOmniKitArraySpec58.dylib`, signs both images with `ldid` and runs the
client on the iPad as `mobile` with `LD_LIBRARY_PATH` pointing at the dylib.

Swift 5.8 with the iOS 16.5 SDK does **not** emit the `..._Ts5` AnyObject
prespecializations for ordinary Swift source: that stdlib interface declares no
`@_specialize(exported: true, ...)` entries (they first appear at iOS 17.0), so
`[AnyObject]`/`ContiguousArray<AnyObject>` code compiles to `_Tg5` linkonce
specializations and inlined bodies. A modern Swift 6 compiler does emit three
of the twelve (`_makeUniqueAndReserveCapacityIfNotUnique`,
`_createNewBuffer`, `_appendElementAssumeUniqueAndCapacity`) for the same
source. `test-client.swift` therefore names the twelve symbols with
`@_silgen_name` declarations so the client's bind table names them. Ten
substitute bodies are called from the checks with values whose layout matches
the declared signature; the two `_consumeAndCreateNew` symbols return an
`@owned` buffer and consume their input, so they stay referenced from a
runtime-false branch without being executed. The ordinary array operations
run the runtime checks.

The link passes the dylib as a positional input before an augmented
`sdk-stub/usr/lib/swift/libswiftCore.tbd` (the system stub plus the twelve
names), so each `_Ts5` import binds to `libOmniKitArraySpec58` rather than the
system `libswiftCore.dylib`. Verified after linking:

```sh
llvm-nm -m -u client | grep _Ts5        # 12 lines "(from libOmniKitArraySpec58)"
llvm-objdump --macho --lazy-bind client | grep libOmniKitArraySpec58
```

`llvm-objdump --macho --dyld-info` prints no rows for the legacy bind tables
that this `ld64.lld` emits, so `--lazy-bind` is the dump used here. On
iPad6,4 / iPadOS 16.7.16 the client prints
`PASS: Array AnyObject specializations behave`; under
`DYLD_PRINT_BINDINGS=1` all twelve bind to `libOmniKitArraySpec58.dylib`.

## Limits

- arm64, iOS 16+ only, and only the twelve `SwiftCore.Array` specializations.
- Swift 5.8 / SDK 16.5 cannot emit the `_Ts5` imports from normal source; the
  client's `@_silgen_name` declarations are the route to binding them. The
  device test shows ten substitute bodies behave and the ordinary array paths
  pass while the twelve declarations bind to the dylib; it does not show the
  compiler emitting `_Ts5` calls itself.
- `Array`/`ContiguousArray` element-typed operations for non-`AnyObject`
  elements are out of scope.
