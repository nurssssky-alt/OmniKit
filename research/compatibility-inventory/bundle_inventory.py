#!/usr/bin/env python3
"""Inventory local app bundle Mach-O metadata without executing or decrypting it."""
import argparse
import hashlib
import json
import plistlib
import re
import subprocess
from pathlib import Path

MAGIC = {bytes.fromhex(x) for x in ('feedface', 'cefaedfe', 'feedfacf', 'cffaedfe', 'cafebabe', 'bebafeca', 'cafebabf', 'bfbafeca')}


def command(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.PIPE)


def parse_dyld(text):
    images = []
    current = None
    section = None
    for line in text.splitlines():
        match = re.match(r'^.+ \[([^\]]+)\]:$', line)
        if match:
            current = {'architecture': match.group(1), 'platforms': [], 'dependencies': []}
            images.append(current)
            section = None
        elif line.strip().startswith('-'):
            section = line.strip()[1:].rstrip(':')
        elif current and section == 'platform':
            fields = line.split()
            if len(fields) == 3 and fields[0] != 'platform':
                current['platforms'].append(dict(zip(('platform', 'minimum_os', 'sdk'), fields)))
        elif current and section == 'linked_dylibs':
            fields = line.split()
            if fields and fields[-1].startswith(('/', '@')):
                current['dependencies'].append({'path': fields[-1], 'attributes': fields[:-1]})
    if not images:
        raise ValueError('dyld_info returned no architecture records')
    return images


def fallback_otool(path):
    """Use load commands when dyld_info refuses a protected or malformed image."""
    architectures = command('xcrun', 'lipo', '-archs', str(path)).strip().split()
    if not architectures:
        raise ValueError('lipo returned no architectures')
    slices = []
    load_commands = {'LC_LOAD_DYLIB': [], 'LC_LOAD_WEAK_DYLIB': ['weak-link'],
                     'LC_REEXPORT_DYLIB': ['re-export'], 'LC_LOAD_UPWARD_DYLIB': ['upward'],
                     'LC_LAZY_LOAD_DYLIB': ['lazy']}
    for arch in architectures:
        output = command('xcrun', 'otool', '-arch', arch, '-l', str(path))
        image = {'architecture': arch, 'platforms': [], 'dependencies': []}
        for block in re.split(r'(?m)^Load command \d+\s*$', output)[1:]:
            match = re.search(r'(?m)^\s*cmd (\S+)', block)
            if not match:
                continue
            kind = match.group(1)
            if kind in load_commands:
                name = re.search(r'(?m)^\s*name (.+?) \(offset \d+\)', block)
                if not name:
                    raise ValueError('missing dylib name in ' + kind)
                image['dependencies'].append({'path': name.group(1), 'attributes': load_commands[kind]})
            elif kind in ('LC_BUILD_VERSION', 'LC_VERSION_MIN_IPHONEOS'):
                def field(key):
                    value = re.search(r'(?m)^\s*' + key + r' (\S+)', block)
                    return value.group(1) if value else None
                platform = field('platform') if kind == 'LC_BUILD_VERSION' else '2'
                image['platforms'].append({'platform': {'2': 'iOS', '7': 'iOS Simulator'}.get(platform, platform),
                                           'minimum_os': field('minos') or field('version'), 'sdk': field('sdk')})
        slices.append(image)
    return slices


def inspect_image(path):
    try:
        return parse_dyld(command('xcrun', 'dyld_info', '-platform', '-linked_dylibs', str(path))), 'dyld_info'
    except (subprocess.CalledProcessError, ValueError):
        return fallback_otool(path), 'otool'

def role(path, executable):
    parts = path.parts
    if path == Path(executable):
        return 'main'
    if any(part.endswith('.appex') for part in parts):
        return 'extension'
    if any(part.endswith('.framework') for part in parts):
        return 'framework'
    return 'other'


def scan(bundle):
    bundle = bundle.resolve(strict=True)
    if bundle.suffix != '.app' or not bundle.is_dir():
        raise ValueError('input must be an .app directory')
    with (bundle / 'Info.plist').open('rb') as f:
        plist = plistlib.load(f)
    executable = plist.get('CFBundleExecutable', '')
    if not isinstance(executable, str) or not executable or Path(executable).name != executable:
        raise ValueError('Info.plist has no valid CFBundleExecutable')
    report = {'bundle_identifier': plist.get('CFBundleIdentifier'),
              'version': plist.get('CFBundleShortVersionString'),
              'build': plist.get('CFBundleVersion'),
              'minimum_os_plist': plist.get('MinimumOSVersion'),
              'main_executable': executable,
              'images': [], 'errors': []}
    for path in sorted(bundle.rglob('*')):
        if path.is_symlink() or not path.is_file():
            continue
        relative = path.relative_to(bundle)
        try:
            with path.open('rb') as f:
                if f.read(4) not in MAGIC:
                    continue
                f.seek(0)
                digest = hashlib.file_digest(f, 'sha256').hexdigest()
            image = {'path': str(relative), 'role': role(relative, executable), 'sha256': digest}
            image['slices'], image['metadata_tool'] = inspect_image(path)
            report['images'].append(image)
        except (OSError, subprocess.CalledProcessError, ValueError) as exc:
            report['errors'].append({'path': str(relative), 'error': str(exc)})
    if not any(image['role'] == 'main' for image in report['images']):
        report['errors'].append({'path': executable, 'error': 'main executable missing or not successfully inspected'})
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('bundle', help='Path to a locally available .app bundle')
    parser.add_argument('--output', required=True)
    args = parser.parse_args()
    report = scan(Path(args.bundle))
    Path(args.output).write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print(f"{report['bundle_identifier']}: {len(report['images'])} images, {len(report['errors'])} errors")
    if report['errors']:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
