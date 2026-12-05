# Scoped RunningBoard launch probe

This standalone test requests launch of the temporary `com.nurssssky.omnikit.guiprobe` application using `RBSLaunchContext` with a framework path limited to that target. It does not modify SpringBoard, launchd, system services, global environment variables, or any app's signature. The private APIs were observed on iPadOS 16.7.16 and may differ on other systems.

When run as mobile on the tested device, the test received `RBSServiceErrorDomain` code 1, `Client not authorized`. An accepted request was not observed. Do not treat this fixture as a launcher or as a production OmniKit component; no entitlement or authorization changes were attempted. The target test app was unregistered and removed after testing. `make` compiles the helper locally using the existing iOS 16.5 SDK; building it does not install or launch anything.
