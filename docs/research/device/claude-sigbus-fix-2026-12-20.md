# Past the objc-protorefs SIGBUS: SG_READ_ONLY header patch (2026-12-20)

## Root cause (from the bisect + disassembly)

`libobjc map_images_nolock` walks `__objc_protorefs`; for protocol pointers that
are not canonical/preoptimized it calls `remapProtocol()` and writes the result
back (`str x8, [x27, x25, lsl #3]` at libobjc image offset 0xd004). On iOS 16.7
dyld4 has already mprotected every segment carrying `SG_READ_ONLY` (0x10) in
its segment flags — Claude's `__DATA_CONST` (flag 0x10) — so the write faults
with SIGBUS. A normal run skips the write only because the protocol has the
FIXED_UP flag bit already; with the carrier chain that is not the case.

The 39 path-patched carriers / ObjC root-class stubs were only indirectly
involved: any complete bind set reaches this point.

## Fix (loader-level probe)

Clear the `SG_READ_ONLY` flag of the `__DATA_CONST` segment load command in
memory before resume. In Claude's `LC_SEGMENT_64` for `__DATA_CONST` the flags
field sits at file offset 0xaa4 (value 0x10):

```
launchpatch ... OMNIKIT_BASEPATCHES="0xaa4=00000000"
```

`launchpatch` gained `OMNIKIT_BASEPATCHES="base+offset=hexbytes;..."` and
`OMNIKIT_CODEPATCHES="address=hexbytes;..."` (the latter fails on shared-cache
code pages: `vm_protect` returns KERN_PROTECTION_FAILURE).

Earlier attempt patching one protocol's flags (`0x4b59174 = 0x20000000`,
FIXED_UP) only moved the crash to protocol index 1 — confirming the loop.

## Result

With the flag cleared, Claude gets past `map_images_nolock`, passes
`load_images`, runs `+initialize` methods, and logs appear from its own
bundles (`SnowBoard Loader check passed`, `Initialising Snowboard ...`).
It then dies with SIGILL (`EXC_BAD_INSTRUCTION`) in `bzero` called from a
`CALLING_SOME_+initialize_METHOD` (`Claude-2026-12-20-161057.ips`).

That is the first time Claude has run past dyld and the ObjC runtime
initialisation on this iPad. The SIGILL is a new, later failure.
