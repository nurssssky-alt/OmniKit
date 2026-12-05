THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64


TARGET := iphone:clang:16.5:15.0


include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OmniKit

OmniKit_FILES = $(shell find Sources/OmniKit -name '*.swift') $(shell find Sources/OmniKitC -name '*.m' -o -name '*.c' -o -name '*.mm' -o -name '*.cpp')
OmniKit_SWIFTFLAGS = -ISources/OmniKitC/include
OmniKit_CFLAGS = -fobjc-arc -ISources/OmniKitC/include

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += OmniKitPrefs AppStoreUnlock InstallerUnlock
include $(THEOS_MAKE_PATH)/aggregate.mk
