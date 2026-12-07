# Experimental Observation backport

The Swift sources are from Swift's `swift-5.9-RELEASE` Observation module, licensed under Apache 2.0 with the Swift Runtime Library Exception; see `LICENSE.txt`. `Locking.swift` adds pthread lock destruction, and `Bridge.c` implements the module's lock and thread-local primitives. The original source hashes and adaptation are recorded in `tools/research/observation-probe`.

This component is experimental and excluded from normal packages. It is not automatically selected for any application. Symbol coverage and fixture behavior do not establish ABI equivalence with every iOS 18 build or SwiftUI integration. Do not enable it for apps until the loader and behavioral gaps are resolved.

`tools/research/observation-probe/test-module-device.sh` builds this module and tests it on iPadOS 16.7.16 using directly inserted copies in owned CLI processes. A basic client built with the iPhoneOS 26.5 SDK passed; an older-runtime client also passed property, timing, nested, throwing, thread-local and concurrent-registration checks. A more complex client built with the newer SDK stopped earlier on a missing `libswiftCore` symbol. These are bounded tests, not evidence that Claude or Sora launches.
