ARCHS = arm64
TARGET = iphone:clang:16.5:16.0
include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libOmniKitSwiftUI
libOmniKitSwiftUI_FILES = SymbolContentTransition.swift
libOmniKitSwiftUI_INSTALL_PATH = /Library/OmniKit
libOmniKitSwiftUI_SWIFTFLAGS = -I$(THEOS_OBJ_DIR) -module-name OmniKitSwiftUI -enable-library-evolution -swift-version 5
libOmniKitSwiftUI_LDFLAGS = $(THEOS_OBJ_DIR)/libOmniKitSymbols.dylib -Wl,-install_name,@rpath/libOmniKitSwiftUI.dylib

# Theos names swiftmodules after their library target. Swift imports Symbols by module name.
before-all::
	ln -sf libOmniKitSymbols.swiftmodule "$(THEOS_OBJ_DIR)/arm64/Symbols.swiftmodule"

include $(THEOS_MAKE_PATH)/library.mk
