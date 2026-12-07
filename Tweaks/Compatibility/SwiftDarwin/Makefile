include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libswift_errno libswift_signal libswift_stdio

$(foreach name,$(LIBRARY_NAME),$(eval $(name)_FILES = Reexport.c))
$(foreach name,$(LIBRARY_NAME),$(eval $(name)_INSTALL_PATH = /Library/OmniKit))
# Theos rootless defaults to @rpath; dyld needs the missing system install name.
$(foreach name,$(LIBRARY_NAME),$(eval $(name)_LDFLAGS = -Wl,-reexport_library,$(SYSROOT)/usr/lib/swift/libswiftDarwin.tbd -Wl,-install_name,/usr/lib/swift/$(name).dylib))

include $(THEOS_MAKE_PATH)/library.mk
