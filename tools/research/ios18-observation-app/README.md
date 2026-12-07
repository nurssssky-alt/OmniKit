# iOS 18 Observation test app

`./build.sh` builds an owned, minimal UIKit application with both its plist and Mach-O deployment target set to iOS 18. It uses `ObservationRegistrar` to update a label after an observed mutation. The source and built app contain no account data. The build does not install or launch it.

On 2026-12-07 the arm64 fixture built with the iPhoneOS 26.5 SDK. An attempt to install the ad-hoc-signed IPA on the iPad reached application verification but failed with `ApplicationVerificationFailed`, code `0xe800801c` (no acceptable code signature). The local development provisioning profile did not match the test bundle and device. The failed attempt did not install the app. No signature policy was changed. A valid matching development profile is required for a normal signed installation test; installation, actual UI and compatibility on the device remain unverified.
