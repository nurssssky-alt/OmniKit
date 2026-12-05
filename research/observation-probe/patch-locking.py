#!/usr/bin/env python3
"""Adapt the validated Swift 5.9 mutex wrapper to destroy pthread locks."""
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
changes = [
    ('func _lockUnlock(_: UnsafeRawPointer)\n',
     'func _lockUnlock(_: UnsafeRawPointer)\n\n@_silgen_name("_swift_observation_lock_destroy")\nfunc _lockDestroy(_: UnsafeRawPointer)\n'),
    ('final private class LockedBuffer: ManagedBuffer<State, UnsafeRawPointer> { }',
     'final private class LockedBuffer: ManagedBuffer<State, UnsafeRawPointer> {\n'
     '    deinit { withUnsafeMutablePointerToElements { _lockDestroy(UnsafeRawPointer($0)) } }\n'
     '  }'),
    ('        header.pointee.deinitialize()\n',
     '        header.pointee.deinitialize()\n        _lockDestroy(UnsafeRawPointer(lock))\n'),
]
for old, new in changes:
    if source.count(old) != 1:
        raise SystemExit("unexpected upstream Locking.swift; cannot apply lifecycle adaptation")
    source = source.replace(old, new, 1)
Path(sys.argv[2]).write_text(source)
