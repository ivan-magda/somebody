#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$1"
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
xcodebuild build-for-testing -quiet -project SimulatorAccess/SimulatorAccess.xcodeproj \
    -scheme PhotoAccess -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$build" ARCHS=arm64
products="$build/Build/Products"
mkdir -p "$out/Debug-iphonesimulator"
cp -R "$products/Debug-iphonesimulator/PhotoAccess-Runner.app" "$out/Debug-iphonesimulator/"
cp "$products"/PhotoAccess_*.xctestrun "$out/PhotoAccess.xctestrun"
