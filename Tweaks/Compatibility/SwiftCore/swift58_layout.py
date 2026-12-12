"""Reconstruct the three omitted Swift 5.8 virtual slots for one primary file.

The SDK's public Swift interface leaves out non-public methods, including
their positions in the inherited vtable. Only the private compiler input for
StaticArrayStorage.swift sees these declarations. Never write into the SDK.
"""

import hashlib
from pathlib import Path
import sys


INTERFACE_SHA256 = "b572963195153d28cc6489bbd1d520b771da31e2033c0f54c3a87ced1bb7cf7b"

# Method signatures and order follow Swift 5.8's SwiftNativeNSArray.swift
# and BridgingBuffer.swift. Bodies handle only the static storage subclass.
# Copyright Apple Inc. and the Swift project authors, Apache 2.0 with Runtime
# Library Exception. See ../Observation/LICENSE.txt.
OBJECT_BUFFER = """
  @inlinable internal func withUnsafeBufferOfObjects<Result>(
    _ body: (Swift.UnsafeBufferPointer<Swift.AnyObject>) throws -> Result
  ) rethrows -> Result {
    fatalError("Static array storage requires a typed Foundation bridge")
  }
"""

BRIDGE_BUFFERS = """
  @inlinable internal func _withVerbatimBridgedUnsafeBuffer<Result>(
    _ body: (Swift.UnsafeBufferPointer<Swift.AnyObject>) throws -> Result
  ) rethrows -> Result? {
    return nil
  }
  @inlinable internal func _getNonVerbatimBridgingBuffer() -> Swift.ManagedBufferPointer<Swift._BridgingBufferHeader, Swift.AnyObject> {
    fatalError("Static array storage requires a typed Foundation bridge")
  }
"""

HEADER = """
@usableFromInline @_fixed_layout internal struct _BridgingBufferHeader {
  @usableFromInline internal var count: Swift.Int
}
"""


def compiler_input(interface: bytes) -> str:
    if hashlib.sha256(interface).hexdigest() != INTERFACE_SHA256:
        raise ValueError("Unverified Swift interface. Expected the arm64 Theos iOS 16.5 SDK.")
    source = interface.decode()
    for name, anchor, methods in (
        ("__SwiftNativeNSArrayWithContiguousStorage", "  @objc @inlinable deinit", OBJECT_BUFFER),
        ("__ContiguousArrayStorageBase", "  @inlinable internal func canStoreElements", BRIDGE_BUFFERS),
    ):
        start = source.index(f"internal class {name} :")
        end = source.index("\n}", start)
        index = source.index(anchor, start, end)
        source = source[:index] + methods + source[index:]
    return source + HEADER


if __name__ == "__main__":
    sys.stdout.write(compiler_input(Path(sys.argv[1]).read_bytes()))
