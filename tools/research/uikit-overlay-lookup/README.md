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

Status: script and client built locally (`clang`, `ldid`). Device run is
blocked on 2026-12-19 because `usbmuxd` lost the iPad after a connection
reset (`idevice_id -l` reports no device although the iPad is on USB;
`usbmuxd` is a system service and could not be restarted without root).
Next step: rerun `test-device.sh ipad` when the device is visible again.
