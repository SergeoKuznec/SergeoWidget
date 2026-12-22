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
xattr -cr "$APP"
swiftc -O -suppress-warnings -swift-version 5 -o "$APP/Contents/MacOS/SergeoWidget" Sources/*.swift
# A stable certificate keeps the calendar permission across rebuilds.
ID=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP"
if [ "${1:-}" = install ]; then
  pkill -x SergeoWidget || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/SergeoWidget.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/SergeoWidget.app
fi
