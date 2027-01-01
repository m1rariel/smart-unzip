#!/bin/bash
set -eu
cd "$(dirname "$0")"
name=SmartUnzip
app="build/$name.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.macutilities.$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
export MACOSX_DEPLOYMENT_TARGET=15.0
clang -Wall -Wextra -Werror -O2 -c unzip.c -o build/unzip.o
swiftc -swift-version 6 -O -import-objc-header unzip.h build/unzip.o -larchive main.swift -o "$app/Contents/MacOS/$name"
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
