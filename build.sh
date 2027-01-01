#!/bin/zsh
set -eu
cd "${0:A:h}"
typeset dest="build/ExitBar.app"
typeset src="src"
mkdir -p "$dest/Contents/MacOS"
cp "$src/Info.plist" "$dest/Contents/Info.plist"
xcrun swiftc -swift-version 6 -O -target $(uname -m)-apple-macosx14.0 -module-name ExitBar "$src"/*.swift -o "$dest/Contents/MacOS/ExitBar"
codesign --force --sign - --timestamp=none "$dest"
codesign --verify --strict "$dest"
