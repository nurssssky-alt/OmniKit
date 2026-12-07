# Isolated hook lifetime probe

`./test-device.sh` compiles the experimental native hook and an owned command-line fixture with a test execution-context class. Each fixture process loads the hook with `dlopen`, calls its setter, and runs either an explicit method/observer restoration or no restoration before `dlclose`. It then calls the setter and posts the notification. The script does not attach to SpringBoard or alter installed apps or their preferences.

On the iPadOS 16.7.16 device, both variants survived and `dladdr` still found the hook after `dlclose`. This does not reproduce the Frida injector's lifetime, teardown order, concurrent callbacks, or the real SpringBoard crash, and does not prove that unloading or restoration is safe. The experimental hook remains excluded from the normal package.
