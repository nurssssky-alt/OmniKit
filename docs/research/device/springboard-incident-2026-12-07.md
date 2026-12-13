# SpringBoard incident, 2026-12-07

The user reported that the iPad entered safe mode. The device was left in its current state during this investigation. The installed package before remediation was `0.0.1-23+debug`; it did not include `OmniKitEarlyLaunch`.

The device unified log shows the owned GUI fixture launched at approximately 14:24:11 local time and was being closed at 14:24:18. SpringBoard PID 5398 then exited with `SIGBUS`; launchd restarted it as PID 26799. This followed the agent's temporary native SpringBoard hook and fixture test. The timing makes the test a plausible cause, but the available log has no crash stack or faulting address, and no SpringBoard crash report was found. The exact instruction and mechanism remain unknown. No causal claim about a particular hook, notification observer, or dylib unload is established.

The temporary injection experiment was removed. Normal package builds now exclude both the experimental SpringBoard tweak and its dependent Swift Darwin adapters and Settings controls. Explicit experimental builds remain available for isolated development, but must not be loaded into SpringBoard until the fault is understood and a safe test method is established.

A clean normal package, `0.0.1-34+debug`, was installed while the device remained in safe mode. The package database reported `install ok installed`; neither `OmniKitEarlyLaunch.dylib` nor its filter was present. The SpringBoard PID remained 26799 during installation. Package build and the existing Python test suites passed; normal-mode SpringBoard stability and the original SIGBUS mechanism have not been verified. App Store and installer behavior were not retested.
