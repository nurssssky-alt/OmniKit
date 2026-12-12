ARCHS = arm64
TARGET = iphone:clang:16.5:15.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libOmniKitSymbols
libOmniKitSymbols_FILES = Symbols.swift
libOmniKitSymbols_SWIFTFLAGS = -module-name Symbols -enable-library-evolution -swift-version 5
libOmniKitSymbols_LDFLAGS = -Wl,-install_name,/System/Library/Frameworks/Symbols.framework/Symbols
libOmniKitSymbols_INSTALL_PATH = /Library/OmniKit

include $(THEOS_MAKE_PATH)/library.mk
