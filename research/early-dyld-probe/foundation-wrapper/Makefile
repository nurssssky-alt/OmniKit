SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-foundation-wrapper
CC := xcrun clang
FLAGS := -target arm64-apple-ios15.0 -isysroot $(SDK)

all:
	mkdir -p $(OUT)/override/Foundation.framework
	$(CC) $(FLAGS) -dynamiclib wrapper.c -Wl,-install_name,@rpath/OmniKitFoundation.dylib -Wl,-reexport_library,$(SDK)/System/Library/Frameworks/Foundation.framework/Foundation.tbd -o $(OUT)/override/Foundation.framework/Foundation
	$(CC) $(FLAGS) -fobjc-arc main.m $(OUT)/override/Foundation.framework/Foundation -lobjc -o $(OUT)/probe
	install_name_tool -id /System/Library/Frameworks/Foundation.framework/Foundation $(OUT)/override/Foundation.framework/Foundation
	install_name_tool -change @rpath/OmniKitFoundation.dylib /System/Library/Frameworks/Foundation.framework/Foundation $(OUT)/probe
	ldid -S $(OUT)/override/Foundation.framework/Foundation
	ldid -S $(OUT)/probe

gui: all
	mkdir -p $(OUT)/OmniKitGUIProbe.app
	install_name_tool -id @rpath/OmniKitFoundation.dylib $(OUT)/override/Foundation.framework/Foundation
	$(CC) $(FLAGS) -fobjc-arc app.m $(OUT)/override/Foundation.framework/Foundation -framework UIKit -lobjc -o $(OUT)/OmniKitGUIProbe.app/OmniKitGUIProbe
	install_name_tool -change @rpath/OmniKitFoundation.dylib /System/Library/Frameworks/Foundation.framework/Foundation $(OUT)/OmniKitGUIProbe.app/OmniKitGUIProbe
	cp ../Info.plist $(OUT)/OmniKitGUIProbe.app/Info.plist
	ldid -S $(OUT)/OmniKitGUIProbe.app/OmniKitGUIProbe
	ldid -S $(OUT)/override/Foundation.framework/Foundation

versioned:
	mkdir -p $(OUT)/versioned/Foundation.framework
	$(CC) $(FLAGS) -dynamiclib wrapper.c -Wl,-install_name,/System/Library/Frameworks/Foundation.framework/Foundation -Wl,-current_version,9999.0.0 -Wl,-compatibility_version,300.0.0 -o $(OUT)/versioned/Foundation.framework/Foundation
	$(CC) $(FLAGS) versioned-main.c $(OUT)/versioned/Foundation.framework/Foundation -o $(OUT)/versioned-probe
	ldid -S $(OUT)/versioned/Foundation.framework/Foundation
	ldid -S $(OUT)/versioned-probe
