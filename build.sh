#!/bin/bash
# ./build.sh          build into build/
# ./build.sh install  build, copy to ~/Applications and (re)start
set -euo pipefail
cd "$(dirname "$0")"
# Built outside Desktop: iCloud adds file attributes there that codesign rejects.
APP="$HOME/Library/Caches/SergeoWidget-build/SergeoWidget.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources"
cp -X -R Fonts "$APP/Contents/Resources/"
cp -X icon/AppIcon.icns "$APP/Contents/Resources/"
xattr -cr "$APP"
# Command Line Tools without Xcode may lack the SwiftUI macros of the newest SDK; the 26 SDK builds without them.
CLT=/Library/Developer/CommandLineTools
if [ -z "${SDKROOT:-}" ] && [ "$(xcode-select -p)" = "$CLT" ] && [ ! -e "$CLT/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib" ]; then
  OLD=$(ls -d "$CLT"/SDKs/MacOSX26*.sdk 2>/dev/null | tail -1)
  [ -z "$OLD" ] || export SDKROOT="$OLD"
fi
BIN="$APP/Contents/MacOS/SergeoWidget"
if [ -n "${UNIVERSAL:-}" ]; then
  for a in arm64 x86_64; do
    swiftc -O -suppress-warnings -swift-version 5 -target $a-apple-macosx14.0 -o "$APP/../$a" Sources/*.swift
  done
  lipo -create "$APP/../arm64" "$APP/../x86_64" -output "$BIN"
  rm "$APP/../arm64" "$APP/../x86_64"
else
  swiftc -O -suppress-warnings -swift-version 5 -o "$BIN" Sources/*.swift
fi
# One certificate for every build keeps the calendar permission across updates; without it the build is signed
# ad hoc. A certificate is picked by name: an "Apple Development" one may be revoked, and macOS then removes the app.
ID='SergeoWidget Release'
security find-identity -p codesigning | grep -qF "\"$ID\"" || ID=-
codesign --force --sign "$ID" "$APP"
if [ "${1:-}" = install ]; then
  pkill -x SergeoWidget || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/SergeoWidget.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/SergeoWidget.app
fi
