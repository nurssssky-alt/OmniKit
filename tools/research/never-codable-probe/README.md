# `Never: Codable` witness tables (Swift 5.8)

Experimental replacement library and probe for the two `SwiftCore.Never`
conformance witness tables listed in
[docs/research/claude-requirements.json](../../../docs/research/claude-requirements.json):
`$ss5NeverOSEsWP` (`Swift.Never : Swift.Encodable`) and `$ss5NeverOSesWP`
(`Swift.Never : Swift.Decodable`).

Swift 5.8's `libswiftCore` declares `Never` with `Sendable`, `Error`,
`Equatable`, `Comparable`, `Hashable` and `Identifiable`, but **not** with
`Encodable`/`Decodable`. `figure.swift` compiles the two conformances as a
primary file of the `Swift` module (the same route
`array-specialization-58/specializations.swift` uses), so the compiler emits
the two witness tables, the two conformance descriptors and the two method
bodies under Swift's platform-mangled names. `build.sh` links them into
`libOmniKitNeverCodable.dylib`.

## What the probe answers

The key question: **for code compiled with Swift 5.8 that requires
`Never: Encodable`/`Never: Decodable`, does the compiler reference the witness
tables from `libswiftCore`?**

Answer: **it emits two undefined imports, `$ss5NeverOSEsWP` and
`$ss5NeverOSesWP`, when the conformance is declared inside the `Swift` module
(as it would be in a stdlib that had it).** The witness tables are not
emitted statically inside the client object; the client's `Payload` (a
`struct` with a `Never?` field) synthesises `Codable` against the 
`Swift.Never : Swift.Encodable`/`Swift.Never : Swift.Decodable` conformance and
loads each witness table through a GOT pointer:

```llvm
adrp x4, _$ss5NeverOSEsWP@GOTPAGE
ldr  x4, [x4, _$ss5NeverOSEsWP@GOTPAGEOFF]
```

That is exactly the import shape the research dylib provides: it exports both
witness tables, so a client that imports them binds them to
`libOmniKitNeverCodable.dylib` instead of the system `libswiftCore.dylib`.

Two caveats this probe records explicitly:

- The client only references the **witness tables**, not the conformance
  descriptors (`$ss5NeverOSEsMc`/`$ss5NeverOSesMc`) and not the two method
  bodies. The dylib still exports all six symbols so it is a complete
  replacement for whatever `libswiftCore` would carry.
- A module that declares a *retroactive* copy of the conformance (in
  `extension Never: Encodable` in its own module) emits module-local
  `NeverOSEs<module>C` tables statically inside that object file, with no
  `$ss5NeverOSEsWP` import. Those do **not** satisfy a `libswiftCore` import,
  so a real client fix must provide the conformance from the `Swift` module,
  not from a retroactive extension.

## Sources

`figure.swift` is the primary file compiled as module `Swift`. The two method
bodies are minimal:

- `Never.encode(to:) throws` is empty: a `Never` value can never exist, so
  there is nothing to encode.
- `Never.init(from:) throws` throws `DecodingError.dataCorrupted` describing
  that `Never` cannot be decoded, matching the never-returning nature of the
  type. The `DecodingError` lifecycle symbols this body needs (`$ss13DecodingError...`)
  resolve to `libswiftCore`.

## Build and verification

`./build.sh` needs the Swift 5.8 release Linux toolchain
(`$HOME/.cache/omnikit-theos/toolchain/linux/iphone`), the iPhoneOS 16.5 SDK
and the Swift 5.8 `ldid` at
`$HOME/.cache/omnikit-swift/linux/iphone/bin/ldid`. It builds `Swift.swiftmodule`
from the SDK interface through `Tweaks/Compatibility/SwiftCore/swift58_layout.py`
(same input the array experiment uses), compiles `figure.swift` as a primary
file of `Swift`, then links and signs the dylib.

The `$ss5NeverO...` symbols come out of the compilation with ordinary external
linkage (n_type 0x0f, no `N_PEXT`), so the `array-specialization-58/unhide.py`
step is not needed here and `build.sh` verifies that before linking.

Verified on the built library (`llvm-nm -gU libOmniKitNeverCodable.dylib`):

```text
0000000000004008 T _$ss5NeverO4fromABs7Decoder_p_tKcfC
0000000000004000 T _$ss5NeverO6encode2toys7Encoder_p_tKF
0000000000004d34 S _$ss5NeverOSEsMc
0000000000008030 S _$ss5NeverOSEsWP
0000000000004d44 S _$ss5NeverOSesMc
0000000000008040 S _$ss5NeverOSesWP
```

The dylib imports only `libswiftCore`/`libswiftDarwin`/`libSystem`; its
remaining undefined symbols are the ordinary `libswiftCore` entry points.

## Device client and binding

`test-device.sh [ssh-host]` compiles `test-client.swift` with the same Swift
5.8 toolchain and SDK. Because the SDK interface lacks the conformance,
`never_codable_interface.py` writes a **private copy** of the interface with
the two conformances appended (the SDK itself is never modified), and the
client is compiled against that overlay with `-I`. The client is then linked
with `libOmniKitNeverCodable.dylib` as a positional input before an augmented
`sdk-stub/usr/lib/swift/libswiftCore.tbd` (system stub plus the six symbols),
so each witness-table import binds to `libOmniKitNeverCodable`.

The client defines `Payload: Codable { var never: Never? }` and runs:

- `decodeThru(Payload.self, "{\"never\":null}")` — decodes through the
  `Decodable` requirement;
- `encodeThru(Payload(never: nil))` — encodes through the `Encodable`
  requirement;
- `roundTrip(Payload.self)` — decode then encode;
- three `@inline(never)` functions that name `Never` itself as the generic
  argument (`neverEncodableRequirement`, `neverDecodableRequirement`,
  `neverRoundTrip`), referenced from a runtime-false branch opaque to the
  optimizer, proving the compiler emits the witness-table imports for a
  direct `Never` generic instantiation.

Verified during the link (`llvm-nm -um client`):

```text
(undefined) external _$ss5NeverOSEsWP (from libOmniKitNeverCodable)
(undefined) external _$ss5NeverOSesWP (from libOmniKitNeverCodable)
```

and the GOT bind table names the dylib for both. On
iPad6,4 / iPadOS 16.7.16 the client prints `PASS: Never Codable witnesses
behave`. Under `DYLD_PRINT_BINDINGS=1` both witness tables bind to
`libOmniKitNeverCodable.dylib`.

## Limits

- arm64, iOS 16+ only, and only the two `Swift.Never` Codable witness tables
  (plus their descriptors and method bodies).
- The client cannot run the `Never` generic encode/decode bodies because
  `Never` has no values; `Payload: Codable` with a nil `Never?` is the
  executable path, and the three direct-`Never` functions are referenced but
  not executed.
- The compiler only emits the `$ss5NeverOSEsWP`/`$ss5NeverOSesWP` imports when
  the conformance is declared inside the `Swift` module. A retroactive
  `extension Never: Encodable` in a client module instead emits module-local
  tables and does not produce these imports.
- This does not measure real application runtime conformance lookup
  (`swift_conformsToProtocol`), only the compile-time import the probe models.