#!/usr/bin/env python3
"""Observe element metadata passed to Foundation by two owned test binaries."""
import argparse
import time
import frida

CODE = '''
const bridge = Module.getGlobalExportByName("$sSa10FoundationE19_bridgeToObjectiveCSo7NSArrayCyF");
const stringType = Module.getGlobalExportByName("$sSSN");
const intType = Module.getGlobalExportByName("$sSiN");
Interceptor.attach(bridge, { onEnter(args) {
    send({string: args[1].equals(stringType), integer: args[1].equals(intType)});
}});
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--frida', default='127.0.0.1:27045')
    args = parser.parse_args()
    device = frida.get_device_manager().add_remote_device(args.frida)
    for kind in ('string', 'integer'):
        events, errors = [], []
        pid = device.spawn(['/var/jb/tmp/omnikit-static-metadata-test/' + kind])
        session = None
        try:
            session = device.attach(pid)
            script = session.create_script(CODE)
            def on_message(message, _):
                if message['type'] == 'send':
                    events.append(message['payload'])
                else:
                    errors.append(message)
            script.on('message', on_message)
            script.load()
            device.resume(pid)
            time.sleep(2)
            expected = {'string': kind == 'string', 'integer': kind == 'integer'}
            if expected not in events or errors:
                raise RuntimeError(f'{kind}: expected {expected}, observed {events}, errors={errors}')
        finally:
            if session:
                try:
                    session.detach()
                except frida.InvalidOperationError:
                    pass
            if any(process.pid == pid for process in device.enumerate_processes()):
                device.kill(pid)
        print(f'PASS: {kind} bridge argument matches element metadata')


if __name__ == '__main__':
    main()
