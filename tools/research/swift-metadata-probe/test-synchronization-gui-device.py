#!/usr/bin/env python3
"""Scoped combined GUI launch experiment for the owned fixture only."""
import argparse
import pathlib
import re
import subprocess
import tempfile
import time

import frida

ROOT = pathlib.Path(__file__).resolve().parents[3]
VESPER = ROOT / "tools/vesper"
FIXTURE = "/var/jb/tmp/omnikit-combined-gui/OmniKitGUIProbe.app"
BUNDLE = "com.nurssssky.omnikit.guiprobe"
SCRIPT = r'''import ObjC from "frida-objc-bridge";
Interceptor.attach(ObjC.classes.FBProcessExecutionContext["- setEnvironment:"].implementation, {
  onEnter(args) {
    try {
      const identity = new ObjC.Object(args[0]).identity();
      if (!identity || !identity.isEmbeddedApplication() ||
          identity.embeddedApplicationIdentifier().toString() !== "com.nurssssky.omnikit.guiprobe") return;
      const env = args[2].isNull() ? ObjC.classes.NSMutableDictionary.dictionary() :
          ObjC.classes.NSMutableDictionary.dictionaryWithDictionary_(new ObjC.Object(args[2]));
      const key = ObjC.classes.NSString.stringWithString_("DYLD_INSERT_LIBRARIES");
      const marker = "/var/jb/tmp/omnikit-combined-gui/Symbols";
      const shim = "/var/jb/tmp/omnikit-combined-gui/libOmniKitMetadataProbe.dylib";
      const errno = "/var/jb/tmp/omnikit-combined-gui/libswift_errno.dylib";
      const observation = "/var/jb/tmp/omnikit-combined-gui/libswiftObservation.dylib";
      const synchronization = "/var/jb/tmp/omnikit-combined-gui/libswiftSynchronization.dylib";
      // Seed a controlled existing entry; this is not an independently installed tweak.
      const previous = env.objectForKey_(key);
      const entries = previous ? previous.toString().split(":").filter(Boolean) : [];
      for (const path of [marker, shim, errno, observation, synchronization]) if (!entries.includes(path)) entries.push(path);
      env.setObject_forKey_(ObjC.classes.NSString.stringWithString_(entries.join(":")), key);
      this.environment = env.retain(); args[2] = env.handle; send("target");
    } catch (e) { send("error: " + e); }
  },
  onLeave() { if (this.environment) this.environment.release(); }
});
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="ipad")
    parser.add_argument("--frida", default="127.0.0.1:27045")
    parser.add_argument("--static-arrays", action="store_true")
    args = parser.parse_args()
    device = frida.get_device_manager().add_remote_device(args.frida)
    if any(p.name == "OmniKitGUIProbe" for p in device.enumerate_processes()):
        raise RuntimeError("fixture already running; stop the owned fixture before testing")
    def ssh(command):
        return subprocess.run(["ssh", args.host, command], check=True, timeout=20, capture_output=True, text=True)
    events, errors, loaded = [], [], []
    session = script = None
    registered = False
    fixture_pid = None
    try:
        ssh(f"test -f {FIXTURE}/OmniKitGUIProbe && test -f /var/jb/tmp/omnikit-combined-gui/Symbols")
        baseline = ssh(f"/var/jb/usr/bin/su mobile -c {FIXTURE}/OmniKitGUIProbe 2>&1").stdout
        if "Library not loaded: /System/Library/Frameworks/Symbols.framework/Symbols" not in baseline:
            raise RuntimeError(f"unexpected baseline result: {baseline}")
        ssh(f"/var/jb/usr/bin/uicache -p {FIXTURE}")
        registered = True
        with tempfile.NamedTemporaryFile(mode="w", suffix=".js", dir=VESPER, delete=False) as source:
            script_source = SCRIPT
            if args.static_arrays:
                script_source = script_source.replace(
                    '[marker, shim, errno, observation, synchronization]',
                    '[marker, shim, errno, observation, synchronization, ' 
                    '"/var/jb/tmp/omnikit-combined-gui/libOmniKitStaticBridge.dylib", '
                    '"/var/jb/tmp/omnikit-combined-gui/libOmniKitBridge.dylib"]')
            source.write(script_source)
            path = pathlib.Path(source.name)
        try:
            code = frida.Compiler().build(str(path), project_root=str(VESPER), source_maps="omitted", compression="terser")
        finally:
            path.unlink(missing_ok=True)
        banner = re.match(r'^📦\n(\d+) [^\n]+\n✄\n', code)
        if banner:
            code = code[banner.end():]
        springboard = next(p for p in device.enumerate_processes() if p.name == "SpringBoard")
        session = device.attach(springboard.pid)
        script = session.create_script(code)
        def message(msg, data):
            value = msg.get("payload", "")
            if msg.get("type") == "error" or str(value).startswith("error:"):
                errors.append(msg)
            elif value == "target":
                events.append(value)
        script.on("message", message)
        script.load()
        ssh(f"/var/jb/usr/bin/uiopen --bundleid {BUNDLE}")
        time.sleep(5)
        processes = [p for p in device.enumerate_processes() if p.name == "OmniKitGUIProbe"]
        if len(processes) == 1:
            fixture_pid = processes[0].pid
        if not events or errors or len(processes) != 1:
            raise RuntimeError(f"launch failed: hook events={len(events)}, errors={errors}, processes={len(processes)}")
        child = device.attach(fixture_pid)
        try:
            probe = child.create_script('send(Process.enumerateModules().map(m => m.name))')
            probe.on("message", lambda msg, data: loaded.extend(msg.get("payload", [])))
            probe.load()
            time.sleep(1)
            probe.unload()
        finally:
            child.detach()
        with tempfile.NamedTemporaryFile(mode="w", suffix=".js", dir=VESPER, delete=False) as ui_source:
            ui_script_source = pathlib.Path(ui_source.name)
        ui_script_source.write_text('''import ObjC from "frida-objc-bridge";
ObjC.schedule(ObjC.mainQueue, () => { try { const app = ObjC.classes.UIApplication.sharedApplication(); const label = app.keyWindow().rootViewController().view(); send(label.text().toString()); } catch(e) { send("error: " + e); } });''')
        try:
            ui_code = frida.Compiler().build(str(ui_script_source), project_root=str(VESPER), source_maps="omitted", compression="terser")
        finally:
            ui_script_source.unlink(missing_ok=True)
        banner = re.match(r'^📦\n(\d+) [^\n]+\n✄\n', ui_code)
        if banner: ui_code = ui_code[banner.end():]
        ui = []
        check_session = device.attach(fixture_pid)
        try:
            check = check_session.create_script(ui_code)
            check.on("message", lambda m, data: ui.append(m.get("payload")))
            check.load()
            time.sleep(2)
            check.unload()
        finally:
            check_session.detach()
        if "OmniKit combined probe passed" not in ui:
            raise RuntimeError(f"fixture UI not confirmed: {ui}")
        required = {"Symbols", "libOmniKitMetadataProbe.dylib", "libswift_errno.dylib", "libswiftObservation.dylib", "libswiftSynchronization.dylib"}
        if args.static_arrays:
            required.update({"libOmniKitStaticBridge.dylib", "libOmniKitBridge.dylib"})
        if not required.issubset(loaded):
            raise RuntimeError("fixture did not load both controlled images")
        print(f"PASS: combined fixture reached its success UI with {len(required)} images loaded")
    finally:
        try:
            try:
                if script:
                    script.unload()
            finally:
                if session:
                    session.detach()
        finally:
            try:
                if fixture_pid is not None:
                    device.kill(fixture_pid)
            finally:
                if registered:
                    ssh(f"/var/jb/usr/bin/uicache -u {FIXTURE}")


if __name__ == "__main__":
    main()
