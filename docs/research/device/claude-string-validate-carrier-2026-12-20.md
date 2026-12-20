# libCore carrier: `String._validate` was a symbolizer alias; the real next
# SIGILL is `swift_conformsToProtocol2` (2026-12-20)

Device: iPad6,4 / iPadOS 16.7.16 (20H392), ssh `ipad` (root). Binary: Claude
1.261204.19 (build 47469503860). Follows
`claude-sigill-bzero-2026-12-20.md`, which ended at a SIGILL in the
`libCore.dylib` carrier (the carrier of `/usr/lib/swift/libswiftCore.dylib`)
at `+0x4000`, symbolized as `String._validate<A>(_:as:)`.

## What was actually being called

The old carrier aliased **all 40** missing libswiftCore symbols to one zero
data slot at `0x4000`. Apple's crash symbolizer picks a symbol by address from
the Mach-O symbol table; the first symtab entry at `0x4000` happened to be
`_$sSS9_validate_2asSSSgSRy8CodeUnitQzG_xmts16_UnicodeEncodingRzlFZ`, so the
previous report named `_validate`. The same artifact produced the earlier
`bzero` name in `sys.dylib`.

`String._validate` was therefore not necessarily the function being called.
Rebuilding the carrier with a real `_validate` (see below) moved the crash to
the shared zero slot `0x40d8`; the report then named the first symtab entry at
that address, `_$ss12_ArrayBufferV13_copyContents12initializings16IndexingIteratorVyAByxGG_SitSryxG_tFyXl_Ts5`
("specialized _ArrayBuffer._copyContents(initializing:)"), which is the same
ambiguity again.

To resolve it, a diagnostic carrier gave **every** one of the 39 remaining
aliases its own zero slot (`0x40d8`, `0x40e0`, ... in `libCore-stubs.txt`
order). Rerunning Claude against it crashed at `libCore+0x41c8`, whose unique
symbol is `_swift_conformsToProtocol2`. That is the function
`Claude+0x4bf24` actually calls (frame 1 `Claude+0x4bf28`), for both the old
and the new carrier.

## Change built

`tools/research/ordinal-patch-probe/core-extras/` builds the carrier with a
real Swift 5.8 body for `String._validate` (`String._fromCodeUnits(_:encoding:
repair:false)?.0`, `@_silgen_name` of the exact mangled name), so that symbol
is real code at `0x4000` if anything ever calls it. The other 39 aliases and
`_omnikit_core_stub_zero` stay at the shared zero slot `0x40D8`
(`/var/jb/tmp/np/libCore.dylib`; original kept at
`/var/jb/tmp/np/libCore.dylib.orig`). `swift_conformsToProtocol2` is still a
zero stub, and that is what Claude calls.

## Result (regular carrier)

Run command unchanged (`OMNIKIT_PATHPAIRS="$(cat pairs.txt)"
OMNIKIT_BASEPATCHES="0xaa4=00000000" ./launchpatch ...`). Reports
`Claude-2026-12-20-171849.ips.forced-by-frida` and
`Claude-2026-12-20-172330.ips.forced-by-frida`:

```
exception  EXC_BAD_INSTRUCTION (SIGILL), codes 1,0
thread     com.apple.root.user-initiated-qos
frame 0    libCore.dylib + 0x40d8      (zero data slot)
frame 1    Claude + 0x4bf28
frame 2..  _dispatch_client_callout    (a GCD worker)
pc = x16 = libCore + 0x40d8
x0  = 0x10560a090  (heap)
x1  = x19 = 0x190171c94 (libswiftCore "protocol descriptor for Equatable")
x2 = 0x30000, x4 = 0x64005
```

Diagnostic distinct-slot carrier (same `_validate` object):

```
frame 0    libCore.dylib + 0x41c8
frame 1    Claude + 0x4bf28
exception  EXC_BAD_INSTRUCTION (SIGILL)
report     Claude-2026-12-20-172243.ips.forced-by-frida
```

`0x41c8` is the unique slot of `_swift_conformsToProtocol2`
(`libCore-stubs.txt` line 32; slot index 30 of the 39 aliases, `0x40d8 + 30*8`).
`_swift_conformsToProtocol2` is a normal bind import in Claude
(`__DATA_CONST __got 0x1049B9698`, libswiftCore) that the iPhoneOS 16.5
`libswiftCore.tbd` omits, so the carrier analysis put it in the zero-stub set.

## Consequences / next step

- Real `String._validate` alone does not advance Claude: the call that
  crashed before never reached `_validate`.
- The next zero stub Claude actually calls is `_swift_conformsToProtocol2`
  (runtime: `swift_conformsToProtocol2(descriptor, type)` — a Swift runtime
  entry point; implemented in libswiftRuntime/swiftCore, not re-exported by
  the 16.5 TBD). Giving it a real body (or checking why Claude calls it, e.g.
  a conditional-conformance/`as?` cast) is the next step.
- The zero-slot symbolizer ambiguity is general: at any shared zero-slot
  address the crash report shows whichever symbol is first in the local
  symtab. A distinct-slot diagnostic build is the way to name the called
  symbol.
