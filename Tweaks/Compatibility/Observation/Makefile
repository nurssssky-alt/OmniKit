ifeq ($(OMNIKIT_EXPERIMENTAL_ASYNC_OBSERVATION),1)
THEOS_OBJ_DIR_NAME = obj-async$(_THEOS_OBJ_DIR_EXTENSION)
SYSROOT ?= $(shell xcrun --sdk iphoneos --show-sdk-path)
ISYSROOT ?= $(SYSROOT)
endif
include $(THEOS)/makefiles/common.mk
LIBRARY_NAME = libswiftObservation
libswiftObservation_FILES = $(wildcard Sources/*.swift) Bridge.c
ifeq ($(OMNIKIT_EXPERIMENTAL_ASYNC_OBSERVATION),1)
libswiftObservation_FILES += Async/Observations.swift
endif
libswiftObservation_INSTALL_PATH = /Library/OmniKit
libswiftObservation_SWIFTFLAGS = -module-name Observation -enable-library-evolution
libswiftObservation_LDFLAGS = -Wl,-install_name,/usr/lib/swift/libswiftObservation.dylib
include $(THEOS_MAKE_PATH)/library.mk
