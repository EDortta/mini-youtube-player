# Requer OS X 10.11+ e o clang da Apple (testado com Xcode 8). Uso: make | make test | make install
APP     = MiniTube
BUNDLE  = build/$(APP).app
CFLAGS  = -O2 -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -mmacosx-version-min=10.11
FW      = -framework Cocoa -framework AVFoundation -framework CoreMedia -framework QuartzCore -framework Security -framework ImageIO
SRC     = $(wildcard src/*.m)

ICON    = $(BUNDLE)/Contents/Resources/$(APP).icns

REMOTE  = $(BUNDLE)/Contents/Resources/remote
LANGS   = $(patsubst res/%,$(BUNDLE)/Contents/Resources/%,$(wildcard res/*.lproj/Localizable.strings))

all: $(BUNDLE)/Contents/MacOS/$(APP) $(ICON) $(LANGS) $(REMOTE)/index.html $(REMOTE)/manifest.webmanifest $(REMOTE)/icon-512.png

$(REMOTE)/%: remote-control/%
	mkdir -p $(dir $@)
	cp $< $@

$(REMOTE)/icon-512.png: $(ICON)
	mkdir -p $(dir $@)
	./build/icon -web $(REMOTE)

$(BUNDLE)/Contents/Resources/%: res/%
	mkdir -p $(dir $@)
	cp $< $@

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
	clang $(CFLAGS) -DTESTING tests/tests.m src/YTLink.m src/YTStream.m src/YTList.m src/YTCaptions.m src/GAccount.m src/RemoteServer.m -o build/tests -framework Foundation -framework Security
	tests/run.sh ./build/tests

# App de teste: fala só com o Google simulado, com chaveiro e preferências próprios.
testapp: all
	rm -rf build/Test.app
	clang $(CFLAGS) -DTESTING $(SRC) -o build/testbin $(FW)
	cp -R $(BUNDLE) build/Test.app
	mv build/testbin build/Test.app/Contents/MacOS/$(APP)
	/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.minitube.test" -c "Add :NSAppTransportSecurity:NSExceptionDomains:localhost:NSExceptionAllowsInsecureHTTPLoads bool true" build/Test.app/Contents/Info.plist

sign: all
	tools/sign.sh $(BUNDLE)

install: sign
	rm -rf /Applications/$(APP).app
	cp -R $(BUNDLE) /Applications/

clean:
	rm -rf build

.PHONY: all test testapp sign install clean
