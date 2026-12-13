THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64


ifneq ($(filter 1,$(OMNIKIT_DIRECT_TEST)),)
TARGET := iphone:clang:16.5:16.0
else
TARGET := iphone:clang:16.5:15.0
endif


include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OmniKit

OmniKit_FILES = $(shell find Tweaks/Compatibility/OmniKit -name '*.swift') $(shell find Tweaks/Compatibility/OmniKitC -name '*.m' -o -name '*.c' -o -name '*.mm' -o -name '*.cpp')
OmniKit_SWIFTFLAGS = -ITweaks/Compatibility/OmniKitC/include
OmniKit_CFLAGS = -fobjc-arc -ITweaks/Compatibility/OmniKitC/include

ifeq ($(OMNIKIT_DIRECT_TEST),1)
OmniKit_FILES += Tweaks/Compatibility/Symbols/Symbols.swift Tweaks/Compatibility/SwiftUI/SymbolContentTransition.swift tools/research/symbols-abi-probe/direct/Contract.swift
OmniKit_SWIFTFLAGS += -D OMNIKIT_DIRECT_TEST
OmniKit_FRAMEWORKS = SwiftUI
endif

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Tweaks/Settings Tweaks/InstallFixes/AppStore Tweaks/InstallFixes/Installer
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
SUBPROJECTS += Tweaks/Compatibility/EarlyLaunch
endif
ifneq ($(filter 1,$(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH) $(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES)),)
SUBPROJECTS += Tweaks/Compatibility/SwiftDarwin Tweaks/Compatibility/Observation Tweaks/Compatibility/Symbols
after-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/Library/OmniKit/Licenses"
	cp Tweaks/Compatibility/Observation/LICENSE.txt "$(THEOS_STAGING_DIR)/Library/OmniKit/Licenses/Swift-LICENSE.txt"
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
SUBPROJECTS += Tweaks/Compatibility/Synchronization Tweaks/Compatibility/SwiftUI
ifneq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
SUBPROJECTS += Tweaks/Compatibility/SwiftCore/Metadata
endif
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_STATIC_ARRAYS),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Static arrays require OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Static arrays are limited to explicitly linked test clients)
endif
after-stage::
	THEOS="$(THEOS)" bash Tweaks/Compatibility/SwiftCore/build-static-arrays.sh "$(THEOS_STAGING_DIR)/Library/OmniKit"
endif
include $(THEOS_MAKE_PATH)/aggregate.mk
