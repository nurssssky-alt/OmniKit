SYSROOT ?= $(shell xcrun --sdk iphoneos --show-sdk-path)
ISYSROOT ?= $(SYSROOT)

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libswiftSynchronization
libswiftSynchronization_FILES = Sources/Metadata.swift
libswiftSynchronization_INSTALL_PATH = /Library/OmniKit
libswiftSynchronization_SWIFTFLAGS = -module-name Synchronization -enable-library-evolution -enable-experimental-feature RawLayout -enable-experimental-feature StaticExclusiveOnly
libswiftSynchronization_LDFLAGS = -Wl,-install_name,/usr/lib/swift/libswiftSynchronization.dylib

include $(THEOS_MAKE_PATH)/library.mk
