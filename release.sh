#!/bin/bash
# ./release.sh   universal build of the version in Info.plist, zipped and signed into releases/
set -euo pipefail
cd "$(dirname "$0")"
UNIVERSAL=1 ./build.sh
V=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
OUT="releases/SergeoWidget-$V.zip"
mkdir -p releases
ditto -c -k --norsrc --noextattr --noacl --keepParent "$HOME/Library/Caches/SergeoWidget-build/SergeoWidget.app" "$OUT"
swift tools/release-sign.swift sign "$OUT"
swift tools/release-sign.swift verify "$OUT"
