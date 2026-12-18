#!/bin/sh
set -e
cd "$(dirname "$0")"
APP="build/AgentVeil.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 Sources/main.swift -o "$APP/Contents/MacOS/AgentVeil" -framework AppKit -framework Carbon
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"
rm -f AgentVeil-0.1.0.zip
ditto -c -k --keepParent "$APP" AgentVeil-0.1.0.zip
echo "Built: $(pwd)/AgentVeil-0.1.0.zip"
