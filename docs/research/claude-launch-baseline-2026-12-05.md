# Claude launch baseline, 2026-12-05

On iPadOS 16.7.16, Claude `1.261204.19` (build `47469503860`) had previously installed successfully. At 22:31:05, a `uiopen --bundleid` request caused SpringBoard to submit a launch request. RunningBoard reported termination of PID 17306 immediately afterward, and Launch Services reported `FBSOpenApplicationServiceErrorDomain` code 3 (`ProcessExited`). The available log did not identify a missing library or symbol. This was a programmatic launch, not an observed home-screen tap.

A separate Frida spawn returned PID 17361, but attaching before resume failed with `NotSupportedError`, reporting a crash in dyld during suspended-process initialization with codes `0x6000000, 0x0`. This is evidence about that Frida launch route, not a crash report for the normal launch or identification of its missing dependency.

Static inventory identifies multiple missing strong dependencies for this build, including Symbols, Observation and Synchronization. Their order and individual responsibility for the normal launch failure remain unverified. No app data or signed app files were changed.
