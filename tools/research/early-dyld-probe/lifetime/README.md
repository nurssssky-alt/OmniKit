# Isolated hook lifetime probe

`./test-device.sh` compiles the experimental native hook and an owned command-line fixture with a test execution-context class. Each fixture process loads the hook with `dlopen`, calls its setter, and runs either an explicit method/observer restoration or no restoration before `dlclose`. It then calls the setter and posts the notification. The script does not attach to SpringBoard or alter installed apps or their preferences.

On the iPadOS 16.7.16 device, both variants survived and `dladdr` still found the hook after `dlclose`. This does not reproduce the Frida injector's lifetime, teardown order, concurrent callbacks, or the real SpringBoard crash, and does not prove that unloading or restoration is safe. The experimental hook remains excluded from the normal package.

Two additional variants unlink the owned test image immediately after `dlclose`, with and without method restoration. Both survived on the same device, and `dladdr` still found the image. This rules out neither a concurrent callback nor a different file lifetime or mapping state in the original SpringBoard experiment.

`tools/vesper/.venv/bin/python tools/research/early-dyld-probe/lifetime/test-concurrent-device.py` uses Frida only on a separate owned command-line process. Four threads repeatedly call its execution-context setter while the test loads the native hook, intercepts it, restores the method, removes the notification observer, and unloads the Frida script. On the iPad the fixture completed 20,000 calls after 467 intercepted calls. This is a bounded test, running under the Frida spawn context; it cannot establish that the real SpringBoard teardown or future launches are safe.
