#!/bin/sh
# LLDB modifies registers of a locally built fixture only; never use on apps/devices.
set -eu
[ "$(uname -m)" = x86_64 ] || { echo 'This fixture only describes macOS x86_64'; exit 2; }
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(CDPATH= cd -- "$here/.." && pwd)
work=$(mktemp -d /tmp/omnikit-dyld-redirect.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun clang -dynamiclib "$root/new-api.c" -install_name @rpath/libProbe.dylib -o "$work/libProbe.dylib"
xcrun clang "$here/client.c" "$work/libProbe.dylib" -Wl,-rpath,"$work" -o "$work/client"
xcrun clang -dynamiclib "$root/old-api.c" -install_name @rpath/libProbe.dylib -o "$work/old.dylib"
xcrun clang -dynamiclib "$here/shim.c" -install_name @rpath/libFlatShim.dylib -o "$work/libFlatShim.dylib"
mv "$work/old.dylib" "$work/libProbe.dylib"
python3 - "$work" <<'PY'
import os, subprocess, sys
root = sys.argv[1]
env = os.environ.copy()
env['DYLD_INSERT_LIBRARIES'] = root + '/libFlatShim.dylib'
result = subprocess.run([root + '/client'], env=env, capture_output=True, text=True, timeout=10)
if result.returncode == 0 or 'Symbol not found: _omnikit_new' not in result.stderr:
    raise SystemExit('FAIL: unexpected no-debugger control: ' + result.stderr)
PY
before=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
    -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$work/libFlatShim.dylib" \
    -o 'process launch --stop-at-entry' \
    -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
    -o 'breakpoint set --address $rcx' -o continue \
    -o "command script import $here/flat_redirect.py" \
    -o 'breakpoint set -r resolveSymbol -s dyld' \
    -o 'breakpoint command add -F flat_redirect.redirect 3' -o continue "$work/client" > "$work/lldb.log" 2>&1 || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'Redirected owned fixture import to flat lookup' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'new: 73 legacy: 1' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
grep -q 'exited with status = 0' "$work/lldb.log" || { cat "$work/lldb.log" >&2; exit 1; }
# A conflicting original symbol demonstrates why unrestricted flat lookup is unsafe.
xcrun clang -dynamiclib "$here/conflict.c" -install_name @rpath/libConflict.dylib -o "$work/libConflict.dylib"
xcrun clang -dynamiclib "$here/alias-shim.c" -install_name @rpath/libAliasShim.dylib -o "$work/libAliasShim.dylib"
run_debugger() {
    libraries=$1
    callback=$2
    log=$3
    OMNIKIT_TEST_PROVIDER="$work/libProbe.dylib" OMNIKIT_TEST_INSERTED="$libraries" OMNIKIT_TEST_ALIAS_PROVIDER="$work/libAliasShim.dylib" xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
        -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$libraries" \
        -o 'process launch --stop-at-entry' \
        -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
        -o 'breakpoint set --address $rcx' -o continue \
        -o "command script import $here/$callback.py" \
        -o 'breakpoint set -r resolveSymbol -s dyld' \
        -o "breakpoint command add -F $callback.redirect 3" -o continue "$work/client" > "$log" 2>&1
}
run_debugger "$work/libConflict.dylib:$work/libFlatShim.dylib" flat_redirect "$work/conflict.log" || true
grep -q 'new: 404 legacy: 1' "$work/conflict.log" || { cat "$work/conflict.log" >&2; exit 1; }
run_debugger "$work/libConflict.dylib:$work/libAliasShim.dylib" alias_redirect "$work/alias.log" || { cat "$work/alias.log" >&2; exit 1; }
grep -q 'Redirected owned fixture import to namespaced alias' "$work/alias.log" || { cat "$work/alias.log" >&2; exit 1; }
grep -q 'new: 73 legacy: 1' "$work/alias.log" || { cat "$work/alias.log" >&2; exit 1; }
grep -q 'exited with status = 0' "$work/alias.log" || { cat "$work/alias.log" >&2; exit 1; }
run_debugger "$work/libConflict.dylib" alias_redirect "$work/no-alias.log" || true
grep -q 'Preserving fixture import: alias provider uncertain' "$work/no-alias.log" || { cat "$work/no-alias.log" >&2; exit 1; }
# A second export of the alias must never win the flat lookup silently.
xcrun clang -dynamiclib "$here/alias-conflict.c" -install_name @rpath/libAliasConflict.dylib -o "$work/libAliasConflict.dylib"
run_debugger "$work/libAliasConflict.dylib:$work/libAliasShim.dylib" alias_redirect "$work/alias-conflict.log" || true
grep -q 'Preserving fixture import: alias provider uncertain' "$work/alias-conflict.log" || { cat "$work/alias-conflict.log" >&2; exit 1; }
grep -q 'Symbol not found: _omnikit_new' "$work/alias-conflict.log" || { cat "$work/alias-conflict.log" >&2; exit 1; }
if grep -q 'Redirected owned fixture import to namespaced alias' "$work/alias-conflict.log"; then
    echo 'FAIL: redirected an ambiguous alias' >&2; exit 1
fi
# Inspect the actual selected provider before the binding is consumed.
verify_selected_provider() {
    libraries=$1
    log=$2
    replacement=${3:-}
    OMNIKIT_TEST_REPLACEMENT="$replacement" OMNIKIT_TEST_PROVIDER="$work/libProbe.dylib" OMNIKIT_TEST_INSERTED="$work/libAliasShim.dylib" OMNIKIT_TEST_ALIAS_PROVIDER="$work/libAliasShim.dylib" \
        xcrun lldb -b -k 'thread backtrace' -k 'process kill' \
        -o "settings set target.env-vars DYLD_INSERT_LIBRARIES=$libraries" \
        -o 'process launch --stop-at-entry' -o 'breakpoint set -r restartWithDyldInCache -s dyld' -o continue \
        -o 'breakpoint set --address $rcx' -o continue \
        -o "command script import $here/resolved_provider.py" -o 'breakpoint set -r resolveSymbol -s dyld' \
        -o 'breakpoint command add -F resolved_provider.redirect 3' -o continue \
        -o 'breakpoint disable 3' -o 'thread step-out' \
        -o 'script resolved_provider.swap_fixture_file_if_requested()' \
        -o 'script resolved_provider.print_result(lldb.frame)' -o continue "$work/client" > "$log" 2>&1
}
verify_selected_provider "$work/libConflict.dylib:$work/libAliasShim.dylib" "$work/provider-good.log" || { cat "$work/provider-good.log" >&2; exit 1; }
grep -q 'PROVIDER_IDENTITY_VERIFIED' "$work/provider-good.log" || { cat "$work/provider-good.log" >&2; exit 1; }
grep -q 'new: 73 legacy: 1' "$work/provider-good.log" || { cat "$work/provider-good.log" >&2; exit 1; }
# Deliberately omit a conflicting image from the fixture's preflight list.
verify_selected_provider "$work/libAliasConflict.dylib:$work/libAliasShim.dylib" "$work/provider-wrong.log" || true
grep -q 'PROVIDER_REJECTED' "$work/provider-wrong.log" || { cat "$work/provider-wrong.log" >&2; exit 1; }
if grep -q 'new:' "$work/provider-wrong.log"; then
    echo 'FAIL: fixture reached main with a wrong alias provider' >&2; exit 1
fi
# Swap only a disposable fixture file after dyld mapped it: equal path is not equal image.
cp "$work/libAliasShim.dylib" "$work/libAliasShim.saved"
cp "$work/libAliasConflict.dylib" "$work/replacement.dylib"
verify_selected_provider "$work/libAliasShim.dylib" "$work/provider-uuid.log" "$work/replacement.dylib" || true
grep -q 'FIXTURE_FILE_REPLACED' "$work/provider-uuid.log" || { cat "$work/provider-uuid.log" >&2; exit 1; }
grep -q 'PROVIDER_REJECTED.*UUID mismatch' "$work/provider-uuid.log" || { cat "$work/provider-uuid.log" >&2; exit 1; }
if grep -q 'new:' "$work/provider-uuid.log"; then
    echo 'FAIL: fixture reached main after provider UUID mismatch' >&2; exit 1
fi
mv "$work/libAliasShim.saved" "$work/libAliasShim.dylib"
# If the original provider exports the API, use it rather than the shim.
xcrun clang -dynamiclib "$here/native.c" -install_name @rpath/libProbe.dylib -o "$work/native.dylib"
mv "$work/native.dylib" "$work/libProbe.dylib"
run_debugger "$work/libConflict.dylib:$work/libAliasShim.dylib" alias_redirect "$work/native.log" || { cat "$work/native.log" >&2; exit 1; }
grep -q 'Using existing fixture export' "$work/native.log" || { cat "$work/native.log" >&2; exit 1; }
grep -q 'new: 19 legacy: 1' "$work/native.log" || { cat "$work/native.log" >&2; exit 1; }
if grep -q 'Redirected owned fixture import to namespaced alias' "$work/native.log"; then
    echo 'FAIL: redirected an existing fixture export' >&2; exit 1
fi
# Direct-symbol inspection cannot resolve reexports. Leave dyld in control.
xcrun clang -dynamiclib "$here/native.c" -install_name @rpath/libNative.dylib -o "$work/libNative.dylib"
xcrun clang -dynamiclib "$root/old-api.c" -Wl,-reexport_library,"$work/libNative.dylib" -install_name @rpath/libProbe.dylib -o "$work/reexport.dylib"
mv "$work/reexport.dylib" "$work/libProbe.dylib"
run_debugger "$work/libConflict.dylib:$work/libAliasShim.dylib" alias_redirect "$work/reexport.log" || { cat "$work/reexport.log" >&2; exit 1; }
grep -q 'Using existing fixture export' "$work/reexport.log" || { cat "$work/reexport.log" >&2; exit 1; }
grep -q 'new: 19 legacy: 1' "$work/reexport.log" || { cat "$work/reexport.log" >&2; exit 1; }
if grep -q 'Redirected owned fixture import to namespaced alias' "$work/reexport.log"; then
    echo 'FAIL: redirected an unexamined reexport' >&2; exit 1
fi
# A missing reexport dependency is uncertainty, not a missing symbol.
mv "$work/libNative.dylib" "$work/libNative.stashed"
PYTHONPATH="$here" python3 - "$work/libProbe.dylib" "$work" <<'PY'
import sys
from fixture_exports import availability
if availability(sys.argv[1], '_omnikit_new', sys.argv[2]) is not None:
    raise SystemExit('FAIL: missing reexport dependency was not marked uncertain')
PY
mv "$work/libNative.stashed" "$work/libNative.dylib"
# An inspected unrelated reexport allows the missing symbol to use the alias.
xcrun clang -dynamiclib "$root/old-api.c" -install_name @rpath/libUnrelated.dylib -o "$work/libUnrelated.dylib"
xcrun clang -dynamiclib "$root/old-api.c" -Wl,-reexport_library,"$work/libUnrelated.dylib" -install_name @rpath/libProbe.dylib -o "$work/reexport-missing.dylib"
mv "$work/reexport-missing.dylib" "$work/libProbe.dylib"
run_debugger "$work/libAliasShim.dylib" alias_redirect "$work/reexport-missing.log" || true
grep -q 'Redirected owned fixture import to namespaced alias' "$work/reexport-missing.log" || { cat "$work/reexport-missing.log" >&2; exit 1; }
grep -q 'new: 73 legacy: 1' "$work/reexport-missing.log" || { cat "$work/reexport-missing.log" >&2; exit 1; }
after=$(shasum -a 256 "$work/client" | cut -d ' ' -f1)
[ "$before" = "$after" ] || { echo 'FAIL: fixture file changed' >&2; exit 1; }
echo 'PASS: native APIs stay native; only the unambiguous fixture alias is selected'
