# Compila no próprio iMac (Xcode 8 / OS X 10.11). Uso: make | make test | make install
APP     = MiniTube
BUNDLE  = build/$(APP).app
CFLAGS  = -O2 -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -mmacosx-version-min=10.11
FW      = -framework Cocoa -framework AVFoundation -framework CoreMedia -framework QuartzCore -framework Security -framework ImageIO
SRC     = $(wildcard src/*.m)

ICON    = $(BUNDLE)/Contents/Resources/$(APP).icns

all: $(BUNDLE)/Contents/MacOS/$(APP) $(ICON)

$(ICON): tools/icon.m
	mkdir -p build/icon.iconset $(BUNDLE)/Contents/Resources
	clang -fobjc-arc -Wno-deprecated-declarations tools/icon.m -o build/icon -framework Cocoa
	./build/icon build/icon.iconset
	iconutil -c icns -o $@ build/icon.iconset

$(BUNDLE)/Contents/MacOS/$(APP): $(SRC) $(wildcard src/*.h) Info.plist
	mkdir -p $(BUNDLE)/Contents/MacOS
	cp Info.plist $(BUNDLE)/Contents/Info.plist
	clang $(CFLAGS) $(SRC) -o $@ $(FW)

test:
	mkdir -p build
	clang $(CFLAGS) tests/tests.m src/YTLink.m src/YTStream.m src/YTList.m -o build/tests -framework Foundation
	./build/tests

install: all
	rm -rf /Applications/$(APP).app
	cp -R $(BUNDLE) /Applications/

clean:
	rm -rf build

.PHONY: all test install clean
