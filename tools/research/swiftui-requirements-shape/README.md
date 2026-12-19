# Shape of the 627 SwiftUI strong requirements

`analysis.py` demangles the 627 unclassified strong SwiftUI imports of Claude
1.261204.19 (from `docs/research/claude-requirements.json`) and classifies
each by what kind of Swift symbol it names. Output is in `result.txt`
(2026-12-19, `swift-demangle` from the Theos Swift 5.8 toolchain on PATH).

| Kind | Count | Meaning |
| --- | ---: | --- |
| Function | 279 | protocol-extension methods / operator functions (thunks not always marked) |
| Accessor | 107 | getters, setters, modify accessors |
| Metadata accessor | 76 | `...VMa` functions returning type metadata |
| Nominal type descriptor | 57 | `...VMn` records of SwiftUI types |
| Conformance descriptor | 47 | `...Mc` |
| Method descriptor | 20 | protocol method descriptors |
| Witness table | 12 | protocol witness tables |
| Protocol descriptor | 9 | `...Mp` |
| Associated type descriptor | 6 | `...TAa`-style |
| Property descriptor | 5 | |
| Base conformance descriptor | 3 | |
| Metadata | 2 | |
| Thunk | 2 | |
| Associated conformance descriptor | 1 | |
| Other | 1 | protocol requirements base descriptor for ShapeView |

122 of the 627 are members of the `SwiftUI.View` protocol extension.

Reading: the bulk is SwiftUI's large protocol ecosystem (View, ViewModifier,
Shape, ShapeView, Animatable, Keyframed, TextRenderer, ...). Almost every
declaration contributes a cluster (accessor/function + metadata accessor +
descriptor + conformance), so the effective number of distinct API surfaces
is ~100-150, not 627. This is research only; none of these names are provided
by OmniKit.

## SDK stub presence (`sdk-presence.py`, 2026-12-19)

Exact-set check of all 1087 Claude requirements against six iPhoneOS 16.5
TAPI stubs (SwiftUI.framework, libswiftUIKit, libswiftFoundation,
UIKit.framework, Foundation.framework, libswiftCore):

| Library | Requirements | Exported by its 16.5 stub | Notes |
| --- | ---: | ---: | --- |
| SwiftUI | 801 | 0 | the SwiftUI.framework stub has 18002 symbols, none equal the required names |
| UIKit | 214 | 107 | all via libswiftUIKit overlay (`binding_target`) |
| Foundation | 32 | 0 | |
| libswiftCore | 40 | 0 | newer runtime names not in the 16.5 stub |

So the 627 SwiftUI strong names are not in the 16.5 SDK under their exact
mangled names (the stub only carries older SwiftUI symbols); they are
attributes of the SwiftUI API family that iOS 18 added.
