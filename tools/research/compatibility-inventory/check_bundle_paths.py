#!/usr/bin/env python3
"""Read-only path presence check for dependencies in a bundle inventory."""
import argparse
import json
from pathlib import Path
import frida

JS = r'''
const cacheAddress = Module.findGlobalExportByName("_dyld_shared_cache_contains_path");
const accessAddress = Module.findGlobalExportByName("access");
const errorAddress = Module.findGlobalExportByName("__error");
const cache = cacheAddress ? new NativeFunction(cacheAddress, "bool", ["pointer"]) : null;
const access = accessAddress ? new NativeFunction(accessAddress, "int", ["pointer", "int"]) : null;
const errnoSlot = errorAddress ? new NativeFunction(errorAddress, "pointer", []) : null;
rpc.exports = {
  inspect(paths) {
    return paths.map(path => {
      const p = Memory.allocUtf8String(path);
      let result = {path, shared_cache: cache ? !!cache(p) : null, accessible: null, errno: null};
      if (access) {
        const rc = access(p, 0);
        result.accessible = rc === 0;
        if (rc !== 0 && errnoSlot) result.errno = errnoSlot().readS32();
      }
      return result;
    });
  },
  capabilities() { return {shared_cache_api: !!cache, access_api: !!access}; }
};
'''


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('inventory', type=Path)
    p.add_argument('--remote', default='127.0.0.1:27045')
    target = p.add_mutually_exclusive_group()
    target.add_argument('--process', default=None, help='Exact process name (default: appstored)')
    target.add_argument('--pid', type=int, help='Inspect this explicit disposable process')
    p.add_argument('--output', required=True, type=Path)
    args = p.parse_args()
    inventory = json.loads(args.inventory.read_text())
    references = {}
    for image in inventory['images']:
        for slice_info in image['slices']:
            for dep in slice_info['dependencies']:
                path = dep['path']
                if path.startswith('/'):
                    references.setdefault(path, []).append({
                        'image': image['path'], 'architecture': slice_info['architecture'],
                        'attributes': dep['attributes']})
    device = frida.get_device_manager().add_remote_device(args.remote)
    process_name = args.process or 'appstored'
    processes = device.enumerate_processes()
    if args.pid is not None:
        candidates = [proc for proc in processes if proc.pid == args.pid]
    else:
        candidates = [proc for proc in processes if proc.name == process_name]
    if len(candidates) != 1:
        target_description = f'PID {args.pid}' if args.pid is not None else repr(process_name)
        raise SystemExit(f'expected one {target_description} process; found {len(candidates)}')
    session = device.attach(candidates[0].pid)
    script = session.create_script(JS)
    script.load()
    try:
        capabilities = script.exports_sync.capabilities()
        checks = script.exports_sync.inspect(sorted(references))
    finally:
        script.unload()
        session.detach()
    for item in checks:
        item['shared_cache'] = None if item['shared_cache'] is None else bool(item['shared_cache'])
        item['accessible'] = None if item['accessible'] is None else bool(item['accessible'])
        item['referenced_by'] = references[item['path']]
    report = {
        'bundle_identifier': inventory.get('bundle_identifier'),
        'process': candidates[0].name, 'pid': candidates[0].pid,
        'method': 'access(F_OK) and _dyld_shared_cache_contains_path in attached process; no dlopen',
        'capabilities': capabilities, 'absolute_dependency_count': len(checks),
        'dependencies': checks,
    }
    args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    missing = [item for item in checks if item['accessible'] is False and item['shared_cache'] == False]
    print(f"{report['bundle_identifier']}: checked {len(checks)} absolute paths; {len(missing)} absent from cache and filesystem")
    if not capabilities['access_api']:
        raise SystemExit('access API unavailable; report has no filesystem determination')


if __name__ == '__main__':
    main()
