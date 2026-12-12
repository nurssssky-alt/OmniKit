# Only for the independently linked arm64 SDK clients.
override ARCHS := arm64
TARGET = iphone:clang:16.5:16.0
include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libOmniKitSwiftMetadata
libOmniKitSwiftMetadata_FILES = SwiftMetadata.c
libOmniKitSwiftMetadata_INSTALL_PATH = /Library/OmniKit
libOmniKitSwiftMetadata_CFLAGS = -Wall -Wextra -Werror
libOmniKitSwiftMetadata_LDFLAGS = -L$(SYSROOT)/usr/lib/swift -lswiftCore \
    -Wl,-install_name,@rpath/libOmniKitSwiftMetadata.dylib \
    -Wl,-exported_symbols_list,$(CURDIR)/exports.txt

include $(THEOS_MAKE_PATH)/library.mk
