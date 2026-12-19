/* Research-only SwiftUI identity carrier used by the ordinal-patch probe.
 *
 * The image is linked with the install name of system SwiftUI and re-exports
 * the SDK's SwiftUI stub, so an inserted image answers to the identity that
 * a Claude SwiftUI import already names. It adds one extra symbol,
 * `_$s7SwiftUI23CoordinateSpaceProtocolMp`, which is missing from the iOS
 * 16.7 SwiftUI dyld cache. The extra export is a zero data stub: this is a
 * loader-mechanism probe, not a SwiftUI compatibility implementation. */
const unsigned long omnikit_swiftui_coordinate_space_protocol_stub = 0;
__asm__(".globl _$s7SwiftUI23CoordinateSpaceProtocolMp\n"
        ".no_dead_strip _$s7SwiftUI23CoordinateSpaceProtocolMp\n"
        "_$s7SwiftUI23CoordinateSpaceProtocolMp = _omnikit_swiftui_coordinate_space_protocol_stub\n");
