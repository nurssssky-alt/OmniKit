SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
CC := xcrun clang
CFLAGS := -target arm64-apple-ios15.0 -isysroot $(SDK)
BUILD := /tmp/omnikit-dyld-probe-build
FRAMEWORK := $(BUILD)/OmniKitProbe.framework

all:
	mkdir -p $(FRAMEWORK)
	$(CC) $(CFLAGS) -dynamiclib probe.c -Wl,-install_name,/System/Library/Frameworks/OmniKitProbe.framework/OmniKitProbe -o $(FRAMEWORK)/OmniKitProbe
	$(CC) $(CFLAGS) main.c $(FRAMEWORK)/OmniKitProbe -o $(BUILD)/probe
	ldid -S $(FRAMEWORK)/OmniKitProbe
	ldid -S $(BUILD)/probe

gui: all
	mkdir -p $(BUILD)/OmniKitGUIProbe.app
	$(CC) $(CFLAGS) -fobjc-arc app.m $(FRAMEWORK)/OmniKitProbe -framework UIKit -framework Foundation -o $(BUILD)/OmniKitGUIProbe.app/OmniKitGUIProbe
	cp Info.plist $(BUILD)/OmniKitGUIProbe.app/Info.plist
	ldid -S $(BUILD)/OmniKitGUIProbe.app/OmniKitGUIProbe
