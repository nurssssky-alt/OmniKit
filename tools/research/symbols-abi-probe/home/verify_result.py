#!/usr/bin/env python3
"""Compare a result file before and after a probe step.

Verifies that the given local result file strictly advanced (st_mtime_ns
strictly increasing) between the two copies and that the after copy contains
exactly the expected UTF-8 bytes. Exits nonzero on stale, missing or mismatch.
No device access; purely local file checks.

The expected line covers the five fixed bundled SDK clients, in this order:
effects, transition, arrays, stress, combined.
"""
import sys
from pathlib import Path

CLIENTS = ("effects", "transition", "arrays", "stress", "combined")
EXPECTED = ("PASS \u00b7 " + " ".join(CLIENTS)).encode("utf-8")


def verify(before: Path, after: Path) -> None:
    """Raise ValueError (stale/mismatch) or OSError (missing) on failure."""
    b = Path(before)
    a = Path(after)

    b_mtime = b.stat().st_mtime_ns
    a_stat = a.stat()
    if not (a_stat.st_mtime_ns > b_mtime):
        raise ValueError(
            f"stale result: before mtime_ns={b_mtime}, "
            f"after mtime_ns={a_stat.st_mtime_ns}"
        )

    data = a.read_bytes()
    if data != EXPECTED:
        raise ValueError(
            f"content mismatch: got {len(data)} bytes, "
            f"expected {len(EXPECTED)}"
        )


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print("usage: verify_result.py BEFORE AFTER", file=sys.stderr)
        return 2
    try:
        verify(Path(argv[1]), Path(argv[2]))
    except (ValueError, OSError) as exc:
        print(f"verify_result: {exc}", file=sys.stderr)
        return 1
    print("PASS: result verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
