#!/usr/bin/env python3
"""Exercise the native hook in SpringBoard for the owned GUI fixture only.

This temporarily loads the hook into SpringBoard. Its implementation is
restored afterwards, but the test dylib remains mapped until SpringBoard exits.
"""
import pathlib
import re
import subprocess
import tempfile
import time
import uuid

import frida

ROOT = pathlib.Path(__file__).resolve().parents[2]
VESPER = ROOT / "tools/vesper"
FIXTURE = "/var/jb/tmp/omnikit-gui-test/OmniKitGUIProbe.app"
BUNDLE = "com.nurssssky.omnikit.guiprobe"

source='''import ObjC from "frida-objc-bridge";
let method, original, hooked, observer, prefs, module, valueYes, valueApps, retain, release;
let count=0;
rpc.exports = {
 setup(hookPath, shimPath) {
  method=ObjC.classes.FBProcessExecutionContext["- setEnvironment:"];
  original=method.implementation;
  const cf=Process.getModuleByName("CoreFoundation");
  retain=new NativeFunction(cf.getExportByName("CFRetain"),"pointer",["pointer"]);
  release=new NativeFunction(cf.getExportByName("CFRelease"),"void",["pointer"]);
  valueYes=ObjC.classes.NSNumber.numberWithBool_(true).retain();
  let path=ObjC.classes.NSString.stringWithString_(shimPath);
  let list=ObjC.classes.NSArray.arrayWithObject_(path);
  valueApps=ObjC.classes.NSDictionary.dictionaryWithObject_forKey_(list, ObjC.classes.NSString.stringWithString_("com.nurssssky.omnikit.guiprobe")).retain();
  prefs=Interceptor.attach(cf.getExportByName("CFPreferencesCopyAppValue"), {
    onEnter(args) { this.key=""; try {if (!args[0].isNull() && !args[1].isNull() && new ObjC.Object(args[1]).toString()==="com.nurssssky.omnikit") this.key=new ObjC.Object(args[0]).toString();} catch(e) {} },
    onLeave(result) {const obj=this.key==="earlyLaunchEnabled" ? valueYes : this.key==="earlyLaunchLibraries" ? valueApps : null; if(obj) {if(!result.isNull()) release(result); result.replace(retain(obj.handle));}}
  });
  module=Module.load(hookPath);
  hooked=method.implementation;
  if(hooked.equals(original)) throw Error("native hook not installed");
  observer=Interceptor.attach(hooked, {onEnter(args) {try {let id=new ObjC.Object(args[0]).identity(); if(id && id.isEmbeddedApplication() && id.embeddedApplicationIdentifier().toString()==="com.nurssssky.omnikit.guiprobe") { count++; }} catch(e) {send("ERROR "+e);}}, onLeave() {}});
  return "ready";
 },
 stats() {return count;},
 stop() {if(observer) observer.detach(); if(method && hooked) {if(!method.implementation.equals(hooked)) throw Error("hook changed concurrently"); method.implementation=original;} if(module) new NativeFunction(module.getExportByName("OmniKitStopObservingPreferences"),"void",[])(); if(prefs) prefs.detach(); if(valueYes) valueYes.release(); if(valueApps) valueApps.release(); return "restored";}
};'''


def ssh(command):
    return subprocess.run(
        ["ssh", "ipad", command], check=True, capture_output=True, text=True, timeout=30
    )


def main():
    device = frida.get_device_manager().add_remote_device("127.0.0.1:27045")
    if any(process.name == "OmniKitGUIProbe" for process in device.enumerate_processes()):
        raise RuntimeError("The owned fixture is already running")
    suffix = uuid.uuid4().hex
    shim = "/var/jb/Library/OmniKit/omnikit-test-probe-" + suffix
    hook = "/var/jb/tmp/omnikit-native-hook-" + suffix + ".dylib"
    created_dir = ssh(
        "if [ -d /var/jb/Library/OmniKit ]; then echo existing; "
        "else mkdir -p /var/jb/Library/OmniKit; echo created; fi"
    ).stdout.strip() == "created"
    session = script = None
    pid = None
    registered = False
    try:
        ssh("cp /var/jb/tmp/omnikit-gui-test/OmniKitProbe.framework/OmniKitProbe " + shim)
        subprocess.run(
            ["scp", "-O", str(ROOT / ".theos/obj/debug/OmniKitEarlyLaunch.dylib"), "ipad:" + hook],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        ssh("/var/jb/usr/bin/uicache -p " + FIXTURE)
        registered = True
        with tempfile.NamedTemporaryFile(mode="w", suffix=".js", dir=VESPER, delete=False) as file:
            file.write(source)
            path = pathlib.Path(file.name)
        try:
            code = frida.Compiler().build(str(path), project_root=str(VESPER), source_maps="omitted", compression="terser")
        finally:
            path.unlink(missing_ok=True)
        banner = re.match(r"^📦\n(\d+) [^\n]+\n✄\n", code)
        if banner:
            code = code[banner.end():]
        springboard = next(process for process in device.enumerate_processes() if process.name == "SpringBoard")
        session = device.attach(springboard.pid)
        script = session.create_script(code)
        script.on("message", lambda message, data: print("Frida:", message, flush=True))
        script.load()
        script.exports_sync.setup(hook, shim)
        ssh("/var/jb/usr/bin/uiopen --bundleid " + BUNDLE)
        time.sleep(5)
        matches = [process for process in device.enumerate_processes() if process.name == "OmniKitGUIProbe"]
        if len(matches) == 1:
            pid = matches[0].pid
        if len(matches) != 1 or not script.exports_sync.stats():
            raise RuntimeError("Fixture did not launch through the native hook")
        child = device.attach(pid)
        try:
            received = []
            probe = child.create_script("send(Process.enumerateModules().map(m => m.path))")
            probe.on("message", lambda message, data: received.extend(message.get("payload", [])))
            probe.load()
            time.sleep(1)
            probe.unload()
        finally:
            child.detach()
        suffix = "/Library/OmniKit/" + pathlib.PurePosixPath(shim).name
        if not any(path.endswith(suffix) for path in received):
            raise RuntimeError("The fixture did not load the expected test image")
        print("PASS: native SpringBoard hook loaded the owned fixture image")
    finally:
        try:
            if pid is not None:
                device.kill(pid)
        finally:
            try:
                try:
                    if script:
                        try:
                            script.exports_sync.stop()
                        finally:
                            script.unload()
                finally:
                    if session:
                        session.detach()
            finally:
                try:
                    if registered:
                        ssh("/var/jb/usr/bin/uicache -u " + FIXTURE)
                finally:
                    cleanup = "rm -f " + shim + " " + hook
                    if created_dir:
                        cleanup += "; rmdir /var/jb/Library/OmniKit 2>/dev/null || true"
                    ssh(cleanup)


if __name__ == "__main__":
    main()
