SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-symbol-probe
CC := xcrun clang
FLAGS := -target arm64-apple-ios15.0 -isysroot $(SDK)

all:
	mkdir -p $(OUT)/old $(OUT)/new
	$(CC) $(FLAGS) -dynamiclib new-api.c -Wl,-install_name,@rpath/libOmniKitAPI.dylib -o $(OUT)/new/libOmniKitAPI.dylib
	$(CC) $(FLAGS) -dynamiclib old-api.c -Wl,-install_name,@rpath/libOmniKitAPI.dylib -o $(OUT)/old/libOmniKitAPI.dylib
	$(CC) $(FLAGS) -dynamiclib shim.c -o $(OUT)/shim.dylib
	$(CC) $(FLAGS) main.c $(OUT)/new/libOmniKitAPI.dylib -o $(OUT)/probe
	ldid -S $(OUT)/old/libOmniKitAPI.dylib
	ldid -S $(OUT)/new/libOmniKitAPI.dylib
	ldid -S $(OUT)/shim.dylib
	ldid -S $(OUT)/probe

constructor: all
	$(CC) $(FLAGS) -dynamiclib constructor.c -o $(OUT)/constructor.dylib
	ldid -S $(OUT)/constructor.dylib

insert-image:
	mkdir -p $(OUT)/insert-image
	$(CC) $(FLAGS) -dynamiclib insert-image.c -Wl,-install_name,/System/Library/Frameworks/Symbols.framework/Symbols -o $(OUT)/insert-image/Symbols
	$(CC) $(FLAGS) insert-main.c $(OUT)/insert-image/Symbols -o $(OUT)/insert-image/client
	ldid -S $(OUT)/insert-image/Symbols
	ldid -S $(OUT)/insert-image/client
