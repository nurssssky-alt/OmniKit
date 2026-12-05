import base64
import sys
from pathlib import Path


def read(path):
    return [line.split("\t") for line in Path(path).read_text().splitlines()]


def decode(value):
    return None if value == "-" else base64.b64decode(value).decode()


reference, candidate = read(sys.argv[1]), read(sys.argv[2])
if len(reference) != 2000 or len(candidate) != 2000:
    raise SystemExit("FAIL: missing probe output")
if any(a[:2] != b[:2] for a, b in zip(reference, candidate)):
    raise SystemExit("FAIL: generated inputs differ between devices")
for column, name in [(2, "strict"), (3, "encoding")]:
    mismatches = [(a, b) for a, b in zip(reference, candidate) if a[column] != b[column]]
    print(f"{name} mismatches: {len(mismatches)} of {len(reference)}")
    for a, b in mismatches[:5]:
        print(f"  {decode(a[1])!r}: reference={decode(a[column])!r}, candidate={decode(b[column])!r}")
