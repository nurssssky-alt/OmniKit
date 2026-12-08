ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
THEOS_OBJ_DIR_NAME = obj-early-settings$(_THEOS_OBJ_DIR_EXTENSION)
else
THEOS_OBJ_DIR_NAME = obj-standard-settings$(_THEOS_OBJ_DIR_EXTENSION)
endif
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = OmniKitPrefs
OmniKitPrefs_FILES = OmniKitPrefs.m
OmniKitPrefs_CFLAGS = -fobjc-arc
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
OmniKitPrefs_CFLAGS += -DOMNIKIT_EXPERIMENTAL_EARLY_LAUNCH=1
endif
OmniKitPrefs_FRAMEWORKS = UIKit Foundation
OmniKitPrefs_PRIVATE_FRAMEWORKS = Preferences
OmniKitPrefs_INSTALL_PATH = /Library/PreferenceBundles
include $(THEOS_MAKE_PATH)/bundle.mk
