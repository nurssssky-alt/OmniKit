// OmniLink adapter: provides the newer SwiftCore entry point the client names
// by forwarding to the older one that iOS 16 exports. Built into two images
// with different install names so the fixture can tell whether dyld selects a
// provider by library path/name or by mere presence in the process.
//
// The packaged implementation lives in Tweaks/Compatibility/SwiftCore/Metadata
// and is the single copy used by the tweak; this file only includes it.
#include "../../../Tweaks/Compatibility/SwiftCore/Metadata/SwiftMetadata.c"
