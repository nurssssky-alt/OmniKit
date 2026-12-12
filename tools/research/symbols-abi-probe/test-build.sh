#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
sdk=${SDK:-/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk}
build=/tmp/omnikit-symbols-fixture.dylib
xcrun swiftc -target arm64-apple-ios15.0 -sdk "$sdk" -module-name Symbols -emit-library -enable-library-evolution "$root/Tweaks/Compatibility/Symbols/Symbols.swift" -o "$build"
nm -gU "$build" | awk '{print $NF}' | sort > /tmp/omnikit-symbols-fixture.exports
missing=$(comm -23 "$here/expected-symbols.txt" /tmp/omnikit-symbols-fixture.exports)
if [ -n "$missing" ]; then
    printf 'Missing symbol names:\n%s\n' "$missing"
    exit 1
fi
echo 'PASS: all 16 recorded symbol names exported; ABI and behavior remain unverified'
