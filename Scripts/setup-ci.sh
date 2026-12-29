#!/bin/bash
set -euo pipefail

# PhotosStore references PHAssetChangeRequest.timeZone in the iOS 27.3 SDK.
export DEVELOPER_DIR=/Applications/Xcode_27.3.app/Contents/Developer
xcodebuild -version
swift --version
echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "$GITHUB_ENV"

version=0.65.1
checksum=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
tools=$(mktemp -d "$RUNNER_TEMP/swiftlint.XXXXXX")
cd "$tools"
curl -fsSL --retry 3 -o swiftlint.zip \
    "https://github.com/realm/SwiftLint/releases/download/$version/portable_swiftlint.zip"
echo "$checksum  swiftlint.zip" | shasum -a 256 -c -
unzip -q swiftlint.zip swiftlint
./swiftlint version
echo "$PWD" >> "$GITHUB_PATH"
