# Symbols ABI Probe

Minimal iOS runner that spawns one bundled client (`effects`) against the
system `Symbols.framework` and compares its stdout with a frozen reference.
The runner loads the bundled adapter while the original system dependency
remains in place.

## build.sh

```
bash build.sh <stage> <native.txt> <.app>
```

- `stage` holds `effects`, `clients.sha256`, `Symbols.framework/Symbols` and
  `libOmniKitSwiftMetadata.dylib`.
- `native.txt` is the expected stdout and must contain `PASS: effects client`.
- `.app` is the output path and must not exist yet since the script creates it.

Requires `THEOS` (or `SDK`) for `iPhoneOS16.5.sdk`, `clang` with `-fuse-ld=lld`,
`ldid`, ImageMagick and `sha256sum`. The script first checks that `effects`
matches the hash recorded in `clients.sha256`, then assembles the bundle and
signs the binary. It only produces files locally and installs nothing.

## check.sh

```
bash check.sh <stage> <native.txt> <.app>
```

Offline verification without a launch. It re-checks the client hash,
byte-compares `effects`, `Symbols.framework/Symbols`,
`libOmniKitSwiftMetadata.dylib` and `native.txt`, confirms both binaries are
executable and asserts that `effects` links the system
`Symbols.framework/Symbols`.

## verify_result.py

Run `python verify_result.py` before and after inspecting the result file. The
first call preserves the modification time and copies the file, the second
compares both copies. The result is 25 bytes long and has no trailing newline,
so tools that append a newline will break the comparison.

## Limits

- One hard-coded client and reference, no external input and no options beyond
  the three paths.
- Every activation starts the client again unless a run is already in progress.
- The only pass criterion is exact stdout equality with `native.txt`. A launch
  failure, a non-zero exit or any byte difference is reported as a failure
  string rather than a partial result.
- The environment is limited to `DYLD_FRAMEWORK_PATH=<bundle>`.
- Verified on iPad6,4 with iPadOS 16.7.16 (CI run 48991536736, prebuilt
  `effects` SHA256
  `4131e518af21475857d77b0136734b89a93ea34eac65f26757dbc97ab20cf552`).
  Three launches, via bundle id plus manual icon tap, all report PASS · 807
  bytes matched.
