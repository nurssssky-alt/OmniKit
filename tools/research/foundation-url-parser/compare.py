import sys
from pathlib import Path


def read(path):
    return [line.split("\t") for line in Path(path).read_text().splitlines()]


reference, candidate = read(sys.argv[1]), read(sys.argv[2])
expected = int(sys.argv[3])
if len(reference) != expected or len(candidate) != expected:
    raise SystemExit("FAIL: missing probe output")
if any(a[:2] != b[:2] for a, b in zip(reference, candidate)):
    raise SystemExit("FAIL: generated inputs differ between devices")
failed = False
for column, name in [(2, "strict"), (3, "encoding")]:
    indices = [a[0] for a, b in zip(reference, candidate) if a[column] != b[column]]
    print(f"{name} mismatches: {len(indices)} of {expected}; indices: {indices[:20]}")
    failed |= bool(indices)
if failed and "--observe" not in sys.argv[4:]:
    raise SystemExit(1)
