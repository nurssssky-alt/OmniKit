#!/usr/bin/env bash
# Feed the 107 UIKit binding_target symbols to a device client that dlopens
# libswiftUIKit.dylib and prints whether each name is present there.
set -euo pipefail
host=${1:-ipad}
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
t="$HOME/.cache/omnikit-theos"
sdk="${SDK:-$t/sdks/iPhoneOS16.5.sdk}"
fw="$t/toolchain/linux/iphone"
out=/tmp/omnikit-uikit-overlay
remote=/var/jb/tmp/omnikit-uikit-overlay
mkdir -p "$out"
python3 - "$root" "$out/names.txt" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1] + "/docs/research/claude-requirements.json"))
names = [r["symbol"] for r in doc["requirements"]
         if r["library"] == "UIKit" and r["stage"] == "binding_target"]
with open(sys.argv[2], "w") as fh:
    fh.write("\n".join(names) + "\n")
print(len(names), "names")
PY
"$fw/bin/clang" -target arm64-apple-ios15.0 -isysroot "$sdk" "$here/lookup.c" -lSystem -o "$out/lookup"
~/.cache/omnikit-swift/linux/iphone/bin/ldid -S "$out/lookup"
ssh "$host" "mkdir -p $remote"
scp -qO "$out/lookup" "$out/names.txt" "$host:$remote/"
ssh "$host" "chmod 755 $remote/lookup; /var/jb/usr/bin/su mobile -c '$remote/lookup < $remote/names.txt'"
