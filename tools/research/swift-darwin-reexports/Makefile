SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-swift-reexports
CC := xcrun clang
DARWIN := $(SDK)/usr/lib/swift/libswiftDarwin.tbd
LIBS := errno signal stdio

all: $(LIBS:%=$(OUT)/libswift_%.dylib)

$(OUT)/libswift_%.dylib: empty.c
	mkdir -p $(OUT)
	$(CC) -target arm64-apple-ios15.0 -isysroot $(SDK) -dynamiclib $< -Wl,-install_name,/usr/lib/swift/libswift_$*.dylib -Wl,-reexport_library,$(DARWIN) -o $@
	ldid -S $@
