SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-wrapper-probe
CC := xcrun clang
FLAGS := -target arm64-apple-ios15.0 -isysroot $(SDK)

all:
	mkdir -p $(OUT)/old $(OUT)/new $(OUT)/wrapper
	$(CC) $(FLAGS) -dynamiclib ../symbol/new-api.c -Wl,-install_name,@rpath/libOmniKitAPI.dylib -o $(OUT)/new/libOmniKitAPI.dylib
	$(CC) $(FLAGS) -dynamiclib ../symbol/old-api.c -Wl,-install_name,@rpath/libOmniKitAPI.dylib -o $(OUT)/old/libOmniKitAPI.dylib
	$(CC) $(FLAGS) -dynamiclib ../symbol/shim.c -Wl,-install_name,@rpath/libOmniKitWrapper.dylib -Wl,-reexport_library,$(OUT)/old/libOmniKitAPI.dylib -o $(OUT)/wrapper/libOmniKitAPI.dylib
	install_name_tool -id @rpath/libOmniKitAPI.dylib $(OUT)/wrapper/libOmniKitAPI.dylib
	install_name_tool -change @rpath/libOmniKitAPI.dylib @loader_path/libOmniKitOriginal.dylib $(OUT)/wrapper/libOmniKitAPI.dylib
	cp $(OUT)/old/libOmniKitAPI.dylib $(OUT)/wrapper/libOmniKitOriginal.dylib
	$(CC) $(FLAGS) main.c $(OUT)/new/libOmniKitAPI.dylib -o $(OUT)/probe
	ldid -S $(OUT)/new/libOmniKitAPI.dylib
	ldid -S $(OUT)/old/libOmniKitAPI.dylib
	ldid -S $(OUT)/wrapper/libOmniKitAPI.dylib
	ldid -S $(OUT)/wrapper/libOmniKitOriginal.dylib
	ldid -S $(OUT)/probe
