SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-cache-wrapper
CC := xcrun clang
FLAGS := -target arm64-apple-ios15.0 -isysroot $(SDK)

all:
	mkdir -p $(OUT)/override
	$(CC) $(FLAGS) -dynamiclib wrapper.c -Wl,-install_name,@rpath/libOmniKitWrapper.dylib -Wl,-reexport_library,$(SDK)/usr/lib/libcompression.tbd -o $(OUT)/override/libcompression.dylib
	$(CC) $(FLAGS) main.c $(OUT)/override/libcompression.dylib -o $(OUT)/probe
	install_name_tool -id /usr/lib/libcompression.dylib $(OUT)/override/libcompression.dylib
	install_name_tool -change @rpath/libOmniKitWrapper.dylib /usr/lib/libcompression.dylib $(OUT)/probe
	ldid -S $(OUT)/override/libcompression.dylib
	ldid -S $(OUT)/probe
