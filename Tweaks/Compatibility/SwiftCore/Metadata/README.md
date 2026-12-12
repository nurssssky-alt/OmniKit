# Experimental Swift metadata compatibility

This arm64-only library forwards five newer runtime entry points to their
corresponding iOS 16 Swift runtime functions. It is included only when
`OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and the early-launch experiment
is disabled. Clients must explicitly link it. It does not change the provider
of imports already linked to system SwiftCore.

The iPad tests cover selected concrete and generic names, metadata states,
one opaque descriptor, and a protocol conformance. Signed descriptors on
arm64e and arbitrary runtime behavior are not verified. Do not treat this
library as a complete Swift runtime backport.
