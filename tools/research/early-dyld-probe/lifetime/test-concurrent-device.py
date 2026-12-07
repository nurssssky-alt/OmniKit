#!/usr/bin/env python3
"""Exercise temporary hook installation and removal in an owned process only."""
import pathlib
import re
import subprocess
import tempfile
import threading
import time

import frida

ROOT = pathlib.Path(__file__).resolve().parents[4]
VESPER = ROOT / "tools/vesper"
HERE = pathlib.Path(__file__).resolve().parent
SCRIPT = r'''import ObjC from "frida-objc-bridge";
let method, original, hooked, observer, preferences, module, yes, empty, apps, retain, release;
let count = 0;
rpc.exports = {
  setup(path) {
    method = ObjC.classes.FBProcessExecutionContext["- setEnvironment:"];
    original = method.implementation;
    const cf = Process.getModuleByName("CoreFoundation");
    retain = new NativeFunction(cf.getExportByName("CFRetain"), "pointer", ["pointer"]);
    release = new NativeFunction(cf.getExportByName("CFRelease"), "void", ["pointer"]);
    yes = ObjC.classes.NSNumber.numberWithBool_(true).retain();
    empty = ObjC.classes.NSString.stringWithString_("").retain();
    apps = ObjC.classes.NSDictionary.dictionary().retain();
    preferences = Interceptor.attach(cf.getExportByName("CFPreferencesCopyAppValue"), {
      onEnter(args) {
        this.key = "";
        if (!args[0].isNull() && !args[1].isNull() && new ObjC.Object(args[1]).toString() === "com.nurssssky.omnikit")
          this.key = new ObjC.Object(args[0]).toString();
      },
      onLeave(result) {
        const obj = this.key === "earlyLaunchEnabled" || this.key === "enabled" ? yes :
          this.key === "earlyLaunchLibraries" ? apps : this.key === "earlyLaunchApplications" ? empty : null;
        if (obj) { if (!result.isNull()) release(result); result.replace(retain(obj.handle)); }
      }
    });
    module = Module.load(path);
    hooked = method.implementation;
    if (hooked.equals(original)) throw Error("hook not installed");
    observer = Interceptor.attach(hooked, { onEnter() { count++; } });
  },
  count() { return count; },
  stop() {
    if (observer) observer.detach();
    if (method && hooked) {
      if (!method.implementation.equals(hooked)) throw Error("hook changed concurrently");
      method.implementation = original;
    }
    if (module) new NativeFunction(module.getExportByName("OmniKitStopObservingPreferences"), "void", [])();
    if (preferences) preferences.detach();
    if (yes) yes.release();
    if (empty) empty.release();
    if (apps) apps.release();
  }
};'''


def run(command):
    return subprocess.run(command, check=True, capture_output=True, text=True, timeout=30)


def ssh(command):
    return run(["ssh", "ipad", command]).stdout.strip()


def main():
    work = tempfile.TemporaryDirectory(prefix="omnikit-hook-concurrent.")
    binary = pathlib.Path(work.name) / "omnikit-hook-concurrent"
    sdk = "/Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk"
    run(["xcrun", "clang", "-target", "arm64-apple-ios15.0", "-isysroot", sdk,
         "-fobjc-arc", "-framework", "Foundation", str(HERE / "concurrent.m"), "-o", str(binary)])
    run(["ldid", "-S", str(binary)])
    run(["make", "-C", str(ROOT / "Tweaks/Compatibility/EarlyLaunch"),
         "THEOS=/Users/nurssssky/theos", "THEOS_PACKAGE_SCHEME=rootless", "ARCHS=arm64",
         "TARGET=iphone:clang:16.5:15.0", "all"])
    remote = ssh("/var/jb/usr/bin/mktemp -d /var/jb/tmp/omnikit-hook-concurrent.XXXXXX")
    session = script = None
    pid = None
    try:
        ssh("chmod 755 " + remote)
        dylib = ROOT / "Tweaks/Compatibility/EarlyLaunch/.theos/obj/debug/OmniKitEarlyLaunch.dylib"
        run(["scp", "-O", str(binary), str(dylib), "ipad:" + remote + "/"])
        with tempfile.NamedTemporaryFile(mode="w", suffix=".js", dir=VESPER, delete=False) as file:
            file.write(SCRIPT)
            path = pathlib.Path(file.name)
        try:
            code = frida.Compiler().build(str(path), project_root=str(VESPER), source_maps="omitted", compression="terser")
        finally:
            path.unlink(missing_ok=True)
        banner = re.match(r"^📦\n(\d+) [^\n]+\n✄\n", code)
        if banner:
            code = code[banner.end():]
        device = frida.get_device_manager().add_remote_device("127.0.0.1:27045")
        output = bytearray()
        done = threading.Event()
        terminated = []
        def on_output(process_id, fd, data):
            if process_id == pid and fd in (1, 2):
                output.extend(data)
        device.on("output", on_output)
        pid = device.spawn([remote + "/omnikit-hook-concurrent"], stdio="pipe")
        session = device.attach(pid)
        session.on("detached", lambda reason, crash: (terminated.append((reason, crash)), done.set()))
        device.resume(pid)
        time.sleep(0.5)
        script = session.create_script(code)
        script.load()
        script.exports_sync.setup(remote + "/OmniKitEarlyLaunch.dylib")
        time.sleep(1)
        calls = script.exports_sync.count()
        if not calls:
            raise RuntimeError("hook was not called")
        script.exports_sync.stop()
        script.unload()
        script = None
        if not done.wait(15):
            raise RuntimeError("fixture did not exit")
        if b"PASS: concurrent calls completed" not in output or terminated[0][1] is not None:
            raise RuntimeError(f"fixture failed: {terminated!r}, output={bytes(output)!r}")
        print(f"PASS: {calls} intercepted calls; fixture completed after teardown")
        session = None
        pid = None
    finally:
        if script:
            try:
                script.exports_sync.stop()
            finally:
                script.unload()
        if session:
            session.detach()
        if pid:
            try:
                device.kill(pid)
            except frida.ProcessNotFoundError:
                pass
        ssh("rm -rf " + remote)
        work.cleanup()


if __name__ == "__main__":
    main()
