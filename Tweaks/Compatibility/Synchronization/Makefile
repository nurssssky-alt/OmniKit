include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libswiftSynchronization
libswiftSynchronization_INSTALL_PATH = /Library/OmniKit
libswiftSynchronization_LDFLAGS = -Wl,-install_name,/usr/lib/swift/libswiftSynchronization.dylib

OMNIKIT_SWIFT_VERSION_MAJOR := $(shell $(TARGET_SWIFTC) --version 2>/dev/null | sed -nE '1s/.*version ([0-9]+)\..*/\1/p')
OMNIKIT_IOS_SDK_VERSION_MAJOR := $(firstword $(subst ., ,$(_THEOS_TARGET_SDK_VERSION)))
# BitwiseCopyable and Int128 require the newer Swift standard library in the SDK.
ifneq ($(shell test "$(OMNIKIT_SWIFT_VERSION_MAJOR)" -ge 6 2>/dev/null && test "$(OMNIKIT_IOS_SDK_VERSION_MAJOR)" -ge 18 2>/dev/null && echo yes),)
libswiftSynchronization_FILES = Sources/Metadata.swift
libswiftSynchronization_SWIFTFLAGS = -module-name Synchronization -enable-library-evolution -enable-experimental-feature RawLayout -enable-experimental-feature StaticExclusiveOnly
else
libswiftSynchronization_FILES = Sources/MetadataSwift5.swift
libswiftSynchronization_SWIFTFLAGS = -module-name Synchronization -enable-library-evolution
# Swift 6's consuming requirement has the same owned-value calling convention
# for its BitwiseCopyable argument; export the newer mangled thunk name too.
libswiftSynchronization_LDFLAGS += -Xlinker -alias -Xlinker '_$$s15Synchronization19AtomicRepresentableP06decodeB14Representationyx0bE0QzFZTj' -Xlinker '_$$s15Synchronization19AtomicRepresentableP06decodeB14Representationyx0bE0QznFZTj'
endif

include $(THEOS_MAKE_PATH)/library.mk
