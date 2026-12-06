# Scoped FrontBoard launch experiment

`main.m` requests a launch of the temporary `com.nurssssky.omnikit.guiprobe` fixture with a framework search path. It uses FrontBoard's private debug-environment options and a single debug-applications entitlement. It is an experiment for the user's jailbroken test device, not a component of OmniKit or an icon-launch integration.

On iPadOS 16.7.16, the helper without the entitlement received `FBSOpenApplicationErrorDomain` code 3 with a missing-debug-entitlement message. The helper signed with `entitlements.plist` received an accepted callback, and Frida observed `OmniKitProbe` loaded in the resulting GUI process. The fixture was terminated and unregistered after the test. This is a separate FrontBoard request and does not establish that tapping the ordinary home-screen icon adds the environment or that a stock signed helper can use the entitlement.

Build the GUI fixture using `make -C tools/research/early-dyld-probe gui`. Register the fixture and copy the framework under `/var/jb/tmp/omnikit-gui-test` as referenced by `main.m`. Compile the helper against Foundation using the iOS SDK, sign only the helper with `ldid -Sentitlements.plist`, and run it on the device. Unregister the temporary fixture after testing. Test only the owned fixture; the helper intentionally hardcodes its identifier and path.
