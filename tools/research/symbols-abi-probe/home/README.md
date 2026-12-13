# Symbols ABI Probe home runner

Home Screen runner for five bundled clients.

The runner starts `effects`, `transition`, `arrays`, `stress` and `combined` in
this order. Each spawn adds only `DYLD_FRAMEWORK_PATH=<bundle>`. Every client
runs even after a failure, with no timeout. All five must exit zero. `effects`
output must equal `native.txt` byte for byte (807 bytes). `transition`, `arrays`
and `combined` need one exact PASS line each, `stress` two. Only then it reports

```
PASS · effects transition arrays stress combined
```

49 bytes, no trailing newline.

## Inputs

```
bash build.sh <stage> <native.txt> <output.app>
bash check.sh <stage> <native.txt> <output.app>
```

`stage` must be a full frozen `--static-arrays` stage from
`link-sdk-clients.sh --static-arrays` with all five clients, three adapters,
`Symbols.framework/Symbols` and `clients.sha256`. `build.sh` requires a
nonexistent `output.app`, builds and signs `OmniSymbols`, then runs `check.sh`.
`check.sh` requires an existing bundle and verifies only the positive Symbols
links in `effects`, `transition` and `combined`. `arrays` and `stress` link no
Symbols.

`python verify_result.py BEFORE AFTER` requires a newer mtime and an exact
49-byte match.

## Evidence

2026-12-13, iPad6,4 iPadOS 16.7.16, CI 48991536736, prebuilt stage. Two fresh
bundle-ID launches passed, five binaries byte-identical. Icon confirmed page 1
slot 20. Manual tap tested only on the previous version. No other device claims.