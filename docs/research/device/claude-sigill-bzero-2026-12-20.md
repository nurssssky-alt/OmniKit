# Claude SIGILL in `bzero` after the SG_READ_ONLY fix (2026-12-20)

## Summary

The SIGILL is not about a class `+initialize` calling `bzero` with a bad length.
The `bzero` the faulting `bl` reached was a **zero-data stub in the
`/var/jb/tmp/sys.dylib` carrier** (a replacement for `/usr/lib/libSystem.B.dylib`).
The carrier's generator (`auto-carriers.py`) only read TAPI `exports:` and
ignored `reexports:`, so 16 libSystem functions that 16.5's `libSystem.B.tbd`
re-exports from `libsystem_platform` (`bzero`, `memset`, `memcpy`, `strlen`,
`strcmp`, ...) were treated as "missing from the SDK" and emitted as
`__asm__("_bzero = _omnikit__stub_zero")` aliases pointing at an 8-byte
all-zero `__const` slot at `sys.dylib+0x4000`. Calling one of them jumps into
zero bytes (`udf #0`) and raises `EXC_BAD_INSTRUCTION`/SIGILL.

The crash report names the frame `bzero` only because all 16 aliases share the
same address `sys.dylib+0x4000` and the symbolizer picked the first name.

Fixing `tbd_exports()` to also read `reexports:` and rebuilding the affected
carriers (libSystem.B, libc++.1) removes the SIGILL; the first crash after that
is a different, **genuinely missing Swift 6 stdlib symbol**
(`static String._validate<A>(_:as:)` in `libswiftCore.dylib`), see below.

## Evidence

### Crash report (`Claude-2026-12-20-161057.ips.forced-by-frida`)

```
exception  EXC_BAD_INSTRUCTION (SIGILL), codes 1,0
frame 0  pc = 0x10982c000  image sys.dylib (usedImages[17] base 0x109828000)
         imageOffset 0x4000 — symbolizer calls it "bzero"
frame 1  Claude + 0x357cfac  (== lr)
frame 2  CALLING_SOME_+initialize_METHOD   (libobjc + 0x13598)
frame 3  initializeNonMetaClass
frame 4  initializeAndMaybeRelock
frame 5  lookUpImpOrForward
frame 6  _objc_msgSend_uncached
frame 7  Claude + 0x357cee4
frame 8  load_images
```

Registers: `x16 = 0x10982c000` (same as pc), `x1 = 0x103`, `x2 = 0x103`,
`x0 = 0x1913c32c6` (selector `load`), `x8 = libobjc + 0x37e6f`,
`x28 = OBJC_CLASS_$_Object`, `esr = 0x2000000`.

`0x357cfac` is the return address into Claude's own `+initialize`
implementation (the binary is FairPlay-encrypted: `LC_ENCRYPTION_INFO_64
cryptid=1`, so the file bytes there are ciphertext and cannot be disassembled
statically). The class being initialised is a Claude class, but which one is
irrelevant: the fault is the callee, not the caller.

### `sys.dylib` carrier

Built by `tools/research/ordinal-patch-probe/auto-carriers.py` for
`/usr/lib/libSystem.B.dylib` (`~/omnikit-auto-carriers/liblibSystem.Bc.c`):

```
const unsigned long omnikit__stub_zero = 0;
__asm__(".globl _bzero ... _bzero = _omnikit__stub_zero");
__asm__(".globl _memchr ...");
... 16 aliases: _bzero _memchr _memcmp _memcpy _memmove _memset
               _memset_pattern16 _strchr _strcmp _strcpy _strlcpy _strlen
               _strncmp _strncpy _strnlen _strstr
```

`llvm-nm sys.dylib` shows all 16 symbols at `0x0000000000004000 S`, the same
address as `_omnikit__stub_zero`; `__const` at `0x4000` is eight zero bytes.
`llvm-objdump --macho --exports-trie sys.dylib` has those 16 names all pointing
at `0x4000`.

In the 16.5 SDK `usr/lib/libSystem.B.tbd` these 16 symbols are under
`reexports:` (re-exported from `libsystem_platform.dylib`), not `exports:`:

```yaml
reexports:
  - targets: [ arm64-ios, arm64e-ios ]
    symbols: [ _bcmp, _bzero, _index, _memccpy, _memchr, _memcmp, _memcpy,
               _memmove, _memset, _memset_pattern16, ... _strstr ]
```

`tbd_exports()` in `auto-carriers.py` only iterated `doc.get("exports")`, so
`analyze()` reported all 16 as "missing from the 16.5 TBD" and `build_carrier`
generated zero stubs for them. `-reexport_library libSystem.B.tbd` was still
passed to `ld64.lld` (the carrier has `LC_REEXPORT_DYLIB
/usr/lib/libSystem.B.dylib`), but the carrier's own export trie (with the stub
aliases) won the bind.

The same omission hit `libc++.1.tbd` (43 reexported symbols stubbed in
`/var/jb/tmp/c.dylib`) and `UIKit.tbd` (`_NSTextEncapsulationAttributeName`,
not imported by Claude). `CoreServices.tbd` also has `reexports:` but is not
used by Claude here.

### Why the SIGILL (and not a crash in `libobjc`)

`libobjc`'s `initializeNonMetaClass` calls the `+initialize` implementation
(`CALLING_SOME_+initialize_METHOD`, `objc_msgSend` with `_initialize`), and
this Claude class's initialiser calls one of the stubbed libSystem functions.
`br x16` to `0x10982c000` lands on eight zero bytes: arm64 decodes `0x00000000`
as `udf #0`, hence `EXC_BAD_INSTRUCTION` / SIGILL at `imageOffset 0x4000`.
It is not a bad-length `bzero`; the `bzero` name is just the first alias.

## Fix

1. `auto-carriers.py`: `tbd_exports()` now reads both `exports` and
   `reexports` groups (`groups = exports + reexports`).
2. Rebuilt the affected carriers with the fixed analysis and pushed them to
   `/var/jb/tmp`:
   - `/usr/lib/libSystem.B.dylib` -> `/var/jb/tmp/sys.dylib` (carrier now has
     **0 stubs**, `LC_REEXPORT_DYLIB /usr/lib/libSystem.B.dylib`)
   - `/usr/lib/libc++.1.dylib` -> `/var/jb/tmp/c.dylib` (0 stubs, was 43)
   - the `np/` copies (`liblibSystem.Bc.dylib`, `liblibc++.1c.dylib`) were
     rebuilt by `auto-carriers.py build ... --push`
3. Added `tools/research/ordinal-patch-probe/test_auto_carriers_tbd.py`
   covering that `reexports` symbols are counted as exports.

Run command unchanged (the one in `claude-sigbus-fix-2026-12-20.md`):

```
cd /var/jb/tmp && OMNIKIT_PATHPAIRS="$(cat pairs.txt)" OMNIKIT_BASEPATCHES="0xaa4=00000000" ./launchpatch \
  /var/containers/Bundle/Application/.../Claude.app/Claude \
  "DYLD_LIBRARY_PATH=/var/jb/Library/OmniKit" "DYLD_INSERT_LIBRARIES=..."
```

## What happens after the fix (new failure, different root cause)

With the rebuilt `sys.dylib` and `c.dylib`, Claude gets past the `+initialize`
(SnowBoard logs appear) into GCD threads, then crashes with SIGILL at
`libCore.dylib+0x4000`:

```
Claude-2026-12-20-163300.ips.forced-by-frida
frame 0  static String._validate<A>(_:as:)  0x4000  imageIndex 40 (libCore.dylib)
frame 1  Claude+0x4bf28
frame 2.._dispatch_client_callout ... (a GCD worker)
```

`libCore.dylib` is the carrier for `/usr/lib/swift/libswiftCore.dylib`; it has
36 zero-data stubs for symbols Claude imports that `libswiftCore.tbd` doesn't
export (Swift 6 stdlib additions: `String._validate`, `UTF8Span`, `RangeSet`,
`ArrayBuffer._consumeAndCreateNew`, etc.). `static String._validate` is a
real function the process calls; its stub is at `libCore+0x4000` (zeros) so it
raises SIGILL the same way (frame name shown by symbolizer).

Verified that this symbol really is absent from the device's runtime
`libswiftCore.dylib` (iOS 16.7.16): building a carrier without the
`_$sSS9_validate_2as...` stub (`libCore3.dylib`) makes dyld fail with
`Symbol not found: _$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ
Expected in ... libCore3.dylib` — the real cache image does not export it.

So this is the known "stubs are loader-level placeholders and crash when
actually used" boundary: the carrier chain can bind. To get further, each
missing Swift symbol Claude actually calls needs a real implementation
(adapter/backport in a carrier) or the call has to be avoided — there is no
loader-only zero stub that works for a function that is executed.

## Can `launchpatch` bypass the bzero SIGILL? (`CODEPATCHES`/`BASEPATCHES`)

- `OMNIKIT_BASEPATCHES` only patches bytes at `Claude base + offset`. The
  crashing `br` is in the `sys.dylib` carrier image, not Claude, and the target
  data is in the carrier too; a base patch cannot reach it (and the value it
  would need to patch — the `__const` zeros — is irrelevant; the call has to
  resolve elsewhere).
- `OMNIKIT_CODEPATCHES` fails on shared-cache/carrier code pages: `vm_protect`
  on read-only/executable pages returns `KERN_PROTECTION_FAILURE` (documented
  in the SIGBUS fix note). Even a successful codepatch would only rewrite one
  call site; the sys carrier stub was the real bug.
- A `launchpatch`-level bypass is not the right fix: the carrier rebuild
  removes the bad bind for every caller. If one wanted to keep the old
  carrier, one could `OMNIKIT_PATHPAIRS` map `/usr/lib/libSystem.B.dylib` to
  another carrier or leave the path unpatched (the real libSystem from the
  shared cache has all 16 functions), but the carriers for other libraries
  still need the reexports fix.

## Files

- `tools/research/ordinal-patch-probe/auto-carriers.py` — read `reexports`
- `tools/research/ordinal-patch-probe/test_auto_carriers_tbd.py` — new test
- device `/var/jb/tmp/sys.dylib`, `/var/jb/tmp/c.dylib`,
  `/var/jb/tmp/np/liblibSystem.Bc.dylib`, `/var/jb/tmp/np/liblibc++.1c.dylib`
  rebuilt (device-only, not in git)
- probe files `/var/jb/tmp/sys2.dylib`, `/var/jb/tmp/np/libCore2.dylib`,
  `/var/jb/tmp/np/libCore3.dylib` were used for the experiments and removed
