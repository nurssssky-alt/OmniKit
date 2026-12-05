SDK ?= /Users/nurssssky/theos/sdks/iPhoneOS16.5.sdk
OUT ?= /tmp/omnikit-rbs-launcher

all:
	xcrun clang -target arm64-apple-ios15.0 -isysroot $(SDK) -fobjc-arc main.m -framework Foundation -o $(OUT)
	ldid -S $(OUT)
