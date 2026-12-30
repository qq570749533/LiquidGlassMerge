TARGET = iphone:clang:16.5:15.0
ARCHS = arm64e
FINALPACKAGE = 1
THEOS ?= $(HOME)/theos

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = LiquidGlassMerge
LiquidGlassMerge_FILES = LiquidGlassShared.m QPBatteryGlass.m VitreuxPopupGlass.m
LiquidGlassMerge_CFLAGS = -fno-objc-arc -fno-stack-protector -Wno-deprecated-declarations -Os
LiquidGlassMerge_LDFLAGS = -install_name @loader_path/.jbroot/Library/MobileSubstrate/DynamicLibraries/LiquidGlassMerge.dylib -dead_strip -Wl,-no_data_const

include $(THEOS)/makefiles/tweak.mk
