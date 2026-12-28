#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tag=${1:?Expected vMAJOR.MINOR.PATCH}
out=${2:?Expected an output directory}
version=${tag#v}

if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    [[ "$(plutil -extract CFBundleShortVersionString raw Helper/Info.plist)" != "$version" ]]; then
    echo "Tag $tag must match the helper version in Helper/Info.plist." >&2
    exit 1
fi

make check
make package

if [[ "$(.build/Somebody/somebody --version)" != "$version" ]]; then
    echo "Tag $tag must match the CLI version in CLI.swift." >&2
    exit 1
fi

archive="somebody-macos-arm64-$version.tar.gz"
mkdir -p "$out"
cp .build/somebody-macos-arm64.tar.gz "$out/$archive"
cd "$out"
shasum -a 256 "$archive" > SHA256SUMS
