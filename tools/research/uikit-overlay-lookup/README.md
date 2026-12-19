# UIKit overlay lookup on iPadOS 16.7.16

The 107 UIKit strong imports of Claude 1.261204.19 that the iPhoneOS 16.5 SDK
declares in `libswiftUIKit.dylib` (registry stage `binding_target`,
`provider_hint: libswiftUIKit.dylib`) are not implemented by OmniKit; they are
names that exist on the platform in another image. This probe answers a
narrower question on device: are they present when `libswiftUIKit.dylib` is
loaded?

`lookup.c` dlopens `/usr/lib/swift/libswiftUIKit.dylib` and dlsyms each name
from the registry; `test-device.sh [host]` builds, signs, copies and runs it
as `mobile`.

## Result 2026-12-19, iPad6,4 iPadOS 16.7.16

`SUMMARY 107/107 found in libswiftUIKit.dylib`.

Every one of the 107 binding_target symbols is present in the Swift UIKit
overlay at runtime. The requirement set is therefore not missing API on
iOS 16; it is an import bound to `UIKit` whose implementation lives in
`libswiftUIKit`. Whether a two-level UIKit import can be resolved to that
image is the remaining loader question (the same class as the binding gate).

## Two-handle check (`lookup_all.c`)

`lookup_all.c` opens both `/System/Library/Frameworks/UIKit.framework/UIKit`
and `/usr/lib/swift/libswiftUIKit.dylib` and looks the same names up through
both handles plus the global namespace. Measured on iPadOS 16.7.16:

| Name | via UIKit | via overlay | global |
| --- | --- | --- | --- |
| `$s10Foundation9IndexPathV5UIKitE3rowSivg` | 0 | 1 | 1 |
| `$s5UIKit13UIContentViewMp` | 0 | 1 | 1 |
| `$s5UIKit14UIPointerShapeO12verticalBeamyAC12CoreGraphics7CGFloatV_tcACmFWC` | 0 | 1 | 1 |

So the names are resolved only through the Swift UIKit overlay (or the global
namespace once it is loaded); the UIKit framework handle alone does not
provide them. That is the same two-level-provider shape as the SwiftCore
binding gate: the platform has the implementation, but the recorded UIKit
dependency does not point at it.
