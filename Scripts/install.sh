#!/bin/bash
# Installs a built distribution, independent of the source checkout.
set -euo pipefail
cd "$(dirname "$0")"
prefix="${PREFIX:-$HOME/.local}"
if [[ "$prefix" != /* || ! -x somebody || ! -x SomebodyHelper.app/SomebodyHelper || ! -f Assets/Manifest.json ]]; then
    echo "Run make install from source, or ./install.sh in a complete release with an absolute PREFIX." >&2
    exit 1
fi
target="$prefix/libexec/somebody"
link="$prefix/bin/somebody"
if [[ -L "$target" || ( -e "$target" && ! -f "$target/.somebody-install" ) ]]; then
    echo "Refusing to replace $target. Choose another PREFIX." >&2
    exit 1
fi
if [[ ( -L "$link" || -e "$link" ) && "$(readlink "$link" || true)" != "$target/somebody" ]]; then
    echo "Refusing to replace $link. Choose another PREFIX." >&2
    exit 1
fi
mkdir -p "$prefix/libexec" "$prefix/bin"
stage=$(mktemp -d "$prefix/libexec/.somebody.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/current"
cp -R somebody SomebodyHelper.app SimulatorAccess Assets skills LICENSE "$stage/current/"
touch "$stage/current/.somebody-install"
if [[ -d "$target" ]]; then mv "$target" "$stage/previous"; fi
if ! mv "$stage/current" "$target"; then
    if [[ -d "$stage/previous" ]]; then mv "$stage/previous" "$target"; fi
    exit 1
fi
if [[ ! -L "$link" ]]; then ln -s "$target/somebody" "$link"; fi
echo "Installed $link"
echo "Agent skill: $target/skills/somebody"
