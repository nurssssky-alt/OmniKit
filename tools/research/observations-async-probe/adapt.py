#!/usr/bin/env python3
"""Add an experimental old-iterator conformance to the upstream source."""
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
needle = "    public mutating func next(isolation iterationIsolation: isolated (any Actor)? = #isolation) async throws(Failure) -> Element? {"
if source.count(needle) != 1:
    raise SystemExit("unexpected upstream source; refusing to adapt")
forwarder = "    public mutating func next() async throws -> Element? { try await next(isolation: nil) }\n\n"
Path(sys.argv[2]).write_text(source.replace(needle, forwarder + needle, 1))
