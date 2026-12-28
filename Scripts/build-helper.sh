#!/bin/bash
# Build the embedded Simulator app with the selected Xcode. No signing team,
# project generator or downloaded dependencies are needed.
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:-.build/SomebodyHelper.app}"
mkdir -p "$app"
cp Helper/Info.plist "$app/"
xcrun --sdk iphonesimulator swiftc -swift-version 6 -O -whole-module-optimization \
    -target arm64-apple-ios26.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
    -module-name SomebodyHelper -parse-as-library \
    Sources/somebody/Shared/*.swift Helper/*.swift -o "$app/SomebodyHelper"
xcrun strip -x "$app/SomebodyHelper"
metadata=$(mktemp)
trap 'rm -f "$metadata"' EXIT
xcrun actool --output-format human-readable-text --platform iphonesimulator --minimum-deployment-target 26.0 \
    --target-device iphone --app-icon AppIcon --output-partial-info-plist "$metadata" \
    --compile "$app" Helper/Assets.xcassets
/usr/libexec/PlistBuddy -c "Merge '$metadata'" "$app/Info.plist"
codesign --force --sign - "$app"
