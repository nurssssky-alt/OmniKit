# OmniLink binding gate (P0)

The open architectural question from the roadmap:

> When a third-party binary imports a newer SwiftCore entry point and dyld has
> bound that import to `/usr/lib/swift/libswiftCore.dylib`, can OmniKit make
> the call reach a compatibility implementation without modifying the app?

Earlier evidence: a system-bound fixture kept failing with
`_swift_getTypeByMangledNameInContext2` unresolved after the adapter was
inserted, while the same adapter linked directly into the fixture made it
pass. This probe packages that question as five variants built from **one**
client object and reports what the device does with each.

## Variants

| Variant | Client | How the adapter is supplied | Observed on iPadOS 16.7.16 |
| --- | --- | --- | --- |
| A-control | `client-system`, bound to `libswiftCore` | nothing | exit 134, `missing symbol called` |
| B-explicit | `client-explicit`, bound to `@rpath/libOmniKitCore.dylib` | linked as provider | exit 0, `PASS: newer and older context lookups agree` |
| E-wrong | `client-wrong`, bound to `@rpath/libWrongProvider.dylib` | linked against a provider exporting sentinel values | exit 2, lookup mismatch |
| C-insert-named | `client-system` | `DYLD_INSERT_LIBRARIES=.../libOmniKitCore.dylib` | exit 134, `missing symbol called` |
| D-library-path | `client-system` | `DYLD_LIBRARY_PATH` pointing at the provider | exit 134, `missing symbol called` |
| G-both-paths | `client-system` | both override variables together | exit 134, `missing symbol called` |

A and B show the fixture is diagnostic: the same client object passes only when
it names a provider that exports the newer entry point. E shows the client
compares actual values, not just symbol presence.

C, D and G answer the architectural question: **no runtime override redirects an
import that already names `/usr/lib/swift/libswiftCore.dylib` this way.**
Under `DYLD_PRINT_BINDINGS` on iPadOS 16.7.16, `client-system` bound
`_swift_getTypeByMangledNameInContext2` to `libdyld.dylib` and aborted with
`missing symbol called`. Loading the provider with `dlopen` also leaves the
global lookup empty: a small probe reported a valid handle and provider
address but `dlsym(RTLD_DEFAULT, ...)` returned null.

Therefore the automatic redirection of an already-linked system dependency is
not achievable through the mechanisms tested here. The direction that remains
inside ordinary compatibility work is link-time or build-time selection of the
provider by an application that is built against OmniKit, as B demonstrates.

## Building the system-bound control

The iPhoneOS 16.5 SDK stub does not list the newer names, so the control could
not be linked against it. `sdk-stub/usr/lib/swift/libswiftCore.tbd` is a copy
of the same stub augmented with exactly the names the adapter exports and the
older ones it calls, with the same install name
`/usr/lib/swift/libswiftCore.dylib`. `test-binding-gate-device.sh` uses that
stub when it links `client-system` and the adapter images, and confirms from
the Mach-O bind table that `client-system` still names `libswiftCore`.

## Status

Exercised on iPad6,4 / iPadOS 16.7.16 on 2026-12-16 with the host tools
`clang`, `ld64.lld`, `ldid` from the OmniKit Swift cache and a USB SSH tunnel.
Results are in the table above. The P0 gate therefore **fails**: a
compatibility image cannot be substituted for an already-recorded dependency
by any runtime mechanism tested here. Any plan that assumes automatic
redirection of third-party system imports must rely on a different, untested
mechanism or be recorded as blocked; building the client against the
provider (variant B) is the only demonstrated path.


## Selective import rebinding (2026-12-18)

`redirect-client-fixture.py <client.o> <output>` links the plain client object
with `ld64.lld` so that both of its SwiftCore names start out bound to
`/usr/lib/swift/libswiftCore.dylib`, then appends an
`LC_LOAD_DYLIB @rpath/libOmniKitCore.dylib` and re-points only
`_swift_getTypeByMangledNameInContext2` at it. The older
`_swift_getTypeByMangledNameInContext` stays on the system Core. The script
requires every present target symbol to be libswiftCore-bound first and errors
when neither is present; it only accepts the fixed input path
`/tmp/omnikit-redirect-read/client.o`.

Built output (50 KiB) run on iPadOS 16.7.16 as `mobile` with the provider
directory on `DYLD_LIBRARY_PATH` because the executable has no `LC_RPATH`:

```
dyld[68895]: <client-redirected/bind#3> -> ... (libOmniKitCore.dylib/_swift_getTypeByMangledNameInContext2)
dyld[68895]: <client-redirected/bind#5> -> ... (libswiftCore.dylib/_swift_getTypeByMangledNameInContext)
PASS: newer and older context lookups agree
RC=0
```

So a single SwiftCore import can be served by the OmniKit provider while the
rest of the system Core keeps serving. This is a post-link rewrite of our own
client only; it is not a mechanism that a normal App Store binary accepts.
