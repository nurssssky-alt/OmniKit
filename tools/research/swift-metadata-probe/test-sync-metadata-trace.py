#!/usr/bin/env python3
"""Observe a known metadata failure in the owned synchronization CLI fixture."""
import argparse
import time
import frida

ROOT = '/var/jb/tmp/omnikit-combined-gui/'
SCRIPT = r'''
const descriptor = Module.getGlobalExportByName('$s15Synchronization5_CellVMn');
Interceptor.attach(Module.getGlobalExportByName('swift_getTypeByMangledNameInContext2'), {
    onEnter(args) {
        this.isCell = false;
        this.length = args[1].toInt32();
        try {
            if (this.length >= 6 && args[0].readU8() === 2) {
                const field = args[0].add(1);
                this.isCell = field.add(field.readS32()).readPointer().equals(descriptor);
            }
        } catch (_) {}
    },
    onLeave(result) {
        if (this.isCell) {
            send({length: this.length, isNull: result.isNull()});
            // Allow the event to reach the controller before the known crash.
            Thread.sleep(0.05);
        }
    }
});
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--frida', default='127.0.0.1:27045')
    args = parser.parse_args()
    device = frida.get_device_manager().add_remote_device(args.frida)
    images = ('Symbols', 'libOmniKitMetadataProbe.dylib', 'libswift_errno.dylib',
              'libswiftObservation.dylib', 'libswiftSynchronization.dylib')
    env = {'DYLD_INSERT_LIBRARIES': ':'.join(ROOT + image for image in images)}
    events, errors = [], []
    pid = device.spawn([ROOT + 'sync-cli'], env=env, stdio='pipe')
    session = None
    try:
        session = device.attach(pid)
        script = session.create_script(SCRIPT)
        def message(value, _):
            if value['type'] == 'send':
                events.append(value['payload'])
            else:
                errors.append(value)
        script.on('message', message)
        script.load()
        device.resume(pid)
        time.sleep(4)
        if errors or not any(e.get('isNull') and e.get('length') == 12 for e in events):
            raise RuntimeError(f'expected null Cell metadata was not observed: {events}, {errors}')
        print('PASS: observed null metadata for Cell type in owned fixture')
    finally:
        if session:
            try:
                session.detach()
            except frida.InvalidOperationError:
                pass
        if any(process.pid == pid for process in device.enumerate_processes()):
            device.kill(pid)


if __name__ == '__main__':
    main()
