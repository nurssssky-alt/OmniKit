"""Add the Missing `Never: Encodable`/`Never: Decodable` conformances to a copy
of the SDK Swift interface for the research client.

Swift 5.8's `libswiftCore.dylib` and the SDK's public `arm64-apple-ios`
interface declare `Never` with `Sendable`, `Error`, `Equatable`, `Comparable`,
`Hashable` and `Identifiable` only. The public interface has no Codable
conformance, so Swift source that treats `Never` as `Codable` cannot
type-check. The compiler still resolves conformance requirements through the
interface's conformance table; the two generated witness-table imports are
then `$ss5NeverOSEsWP` and `$ss5NeverOSesWP`, the same symbols the research
dylib exports.

The patch is a private compiler input only: never write into the SDK.
"""

import hashlib
import sys

INTERFACE_SHA256 = "b572963195153d28cc6489bbd1d520b771da31e2033c0f54c3a87ced1bb7cf7b"

CONFORMANCES = """
extension Swift.Never : Swift.Encodable {
  public func encode(to encoder: any Swift.Encoder) throws
}
extension Swift.Never : Swift.Decodable {
  public init(from decoder: any Swift.Decoder) throws
}
"""


def patched(interface: bytes) -> str:
    if hashlib.sha256(interface).hexdigest() != INTERFACE_SHA256:
        raise ValueError("Unverified Swift interface. Expected the arm64 Theos iOS 16.5 SDK.")
    return interface.decode() + CONFORMANCES


if __name__ == "__main__":
    source = patched(open(sys.argv[1], "rb").read())
    if len(sys.argv) > 2:
        open(sys.argv[2], "w").write(source)
    else:
        sys.stdout.write(source)
