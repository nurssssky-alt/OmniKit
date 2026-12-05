# Foundation URL-components differential probe

This research probe compares iPadOS 16's `URLComponents(string:)` with the macOS host's newer `URLComponents(string:encodingInvalidCharacters:)` on synthetic inputs. It does not send network requests or inspect user data. `./test-device.sh` generates the same deterministic 2,000 inputs on both devices, checks that they match, then reports differences in strict and encoding modes. The macOS version is a comparative reference, not a byte-for-byte iOS 18 oracle. The approximate strict candidate (`legacy result == input`) and the legacy encoding behavior are not production fixes.

On the tested macOS 26 / iPadOS 16.7.16 pair, the 2,000-input sample produced 37 strict and 344 encoding differences. The compiler printed an iOS/Mac sysroot warning. These results rule out this naive replacement for the sample; they do not prove that every possible replacement requires a full URL parser or measure real Sora behavior.
