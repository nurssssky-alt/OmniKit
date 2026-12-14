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

| Variant | Client | How the adapter is supplied | Expected |
| --- | --- | --- | --- |
| A-control | `client-system`, bound to `libswiftCore` | nothing | fails: missing symbol |
| B-explicit | `client-explicit` | linked as provider | passes |
| E-wrong | `client-wrong` | linked against a differently named image | passes (control for name matching) |
| C-insert-named | `client-system` | `DYLD_INSERT_LIBRARIES` with an image whose install name is `/usr/lib/swift/libswiftCore.dylib` | the question |
| D-library-path | `client-system` | `DYLD_LIBRARY_PATH` pointing at the adapter | the question |

A and B are the controls that show the fixture is diagnostic. E shows the
client is not checking the provider's name. C and D are the only results that
bear on automatic binding.

## Building the system-bound control

The iPhoneOS 16.5 SDK stub does not list the newer names, so the control could
not be linked against it. `sdk-stub/usr/lib/swift/libswiftCore.tbd` is a copy
of the same stub augmented with exactly the names the adapter exports and the
older ones it calls, with the same install name
`/usr/lib/swift/libswiftCore.dylib`. `test-binding-gate-device.sh` uses that
stub when it links `client-system` and the adapter images, and confirms from
the Mach-O bind table that `client-system` still names `libswiftCore`.

## Status

On 2026-12-14 the script built all five variants locally
(`clang` + `ld64.lld`, arm64, iOS 16.0). The device run could not complete:
the iPad disconnected from USB during the session (`idevice_id` reported no
devices), so the transfer and execution did not happen. No result is claimed
for C or D. Re-run when the iPad is connected again; the result, whichever
way, decides whether the P0 gate passes.
