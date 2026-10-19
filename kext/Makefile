# Tauri Silicon Driver - Kernel Extensions Makefile
# Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.

KEXTS = NVRM NVRMFB NVAccel
BUILD_DIR = build

CXX ?= xcrun -sdk macosx clang++
CXXFLAGS = -std=c++17 -Wall -Wextra -O3 -fno-rtti -fno-exceptions \
           -mkernel -fno-builtin -nostdinc++ \
           -Iinclude -DKERNEL -D__DARWIN_UNIX03

.PHONY: all clean $(KEXTS)

all: $(KEXTS)

$(KEXTS):
	@echo "Building $@.kext..."
	@mkdir -p $(BUILD_DIR)/$@.kext/Contents/MacOS
	@cp $@/Info.plist $(BUILD_DIR)/$@.kext/Contents/Info.plist

clean:
	@rm -rf $(BUILD_DIR)
	@echo "Cleaned build artifacts."
