include $(THEOS)/makefiles/common.mk
LIBRARY_NAME = libswiftObservation
libswiftObservation_FILES = $(wildcard Sources/*.swift) Bridge.c
libswiftObservation_INSTALL_PATH = /Library/OmniKit
libswiftObservation_SWIFTFLAGS = -module-name Observation -enable-library-evolution
libswiftObservation_LDFLAGS = -Wl,-install_name,/usr/lib/swift/libswiftObservation.dylib
include $(THEOS_MAKE_PATH)/library.mk
