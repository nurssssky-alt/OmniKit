SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-swift-metadata-probe
CC := xcrun clang
FLAGS := -target arm64-apple-ios15.0 -isysroot $(SDK)
SWIFT := $(SDK)/usr/lib/swift
CURRENT_SDK ?= $(shell xcrun --sdk iphoneos --show-sdk-path)

all:
	mkdir -p $(OUT)
	$(CC) $(FLAGS) -dynamiclib adapter.c -L$(SWIFT) -lswiftCore -Wl,-install_name,@rpath/libOmniKitMetadataProbe.dylib -o $(OUT)/libOmniKitMetadataProbe.dylib
	$(CC) $(FLAGS) client.c -L$(OUT) -lOmniKitMetadataProbe -L$(SWIFT) -lswiftCore -o $(OUT)/client
	xcrun swiftc -target arm64-apple-ios15.0 -sdk $(SDK) context.swift -L$(OUT) -lOmniKitMetadataProbe -o $(OUT)/context
	ldid -S $(OUT)/libOmniKitMetadataProbe.dylib
	ldid -S $(OUT)/client
	ldid -S $(OUT)/context

system-client:
	mkdir -p $(OUT)
	$(CC) -target arm64-apple-ios16.0 -isysroot $(CURRENT_SDK) client.c -L$(CURRENT_SDK)/usr/lib/swift -lswiftCore -o $(OUT)/client-system
	ldid -S $(OUT)/client-system
