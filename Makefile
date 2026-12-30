SDK ?= iphoneos
CC := xcrun --sdk $(SDK) clang
MIN_IOS := 15.0
DYLIBS := build/AppFolder.dylib

.PHONY: all clean verify

all: $(DYLIBS)

build/AppFolder.dylib: Sources/AppFolder.m
	mkdir -p build
	$(CC) -arch arm64 -miphoneos-version-min=$(MIN_IOS) \
		-dynamiclib -fobjc-arc -O2 -Wall -Wextra \
		-framework Foundation \
		-install_name @executable_path/AppFolder.dylib \
		$< -o $@

verify: build/AppFolder.dylib
	file build/AppFolder.dylib
	file build/AppFolder.dylib | grep -q 'Mach-O 64-bit dynamically linked shared library arm64'
	lipo -info build/AppFolder.dylib
	otool -D build/AppFolder.dylib | grep -q '@executable_path/AppFolder.dylib'
	otool -L build/AppFolder.dylib
	nm build/AppFolder.dylib | grep -q '_AppFolderInit'
	nm -u build/AppFolder.dylib | grep -q '_NSLog'
	otool -l build/AppFolder.dylib | grep -A4 LC_BUILD_VERSION
	echo 'All binary checks passed.'

clean:
	rm -rf build
