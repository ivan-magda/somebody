#!/bin/bash
# Smoke-test the actual archive, including a prefix with spaces and an upgrade.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tar -xzf "$1" -C "$work"
export PREFIX="$work/Test Install"
root="$PREFIX/libexec/somebody"
command="$PREFIX/bin/somebody"
installer="$work/Somebody/install.sh"
license="$work/Somebody/LICENSE"
cmp "$(dirname "$0")/../LICENSE" "$license"

"$installer" >/dev/null
cmp "$license" "$root/LICENSE"
test -L "$command"
codesign --verify --strict "$root/somebody"
test -x "$root/SomebodyHelper.app/SomebodyHelper"
codesign --verify --deep --strict "$root/SomebodyHelper.app"
test -s "$root/SimulatorAccess/PhotoAccess.xctestrun"
codesign --verify --deep --strict "$root/SimulatorAccess/Debug-iphonesimulator/PhotoAccess-Runner.app"
test -s "$root/skills/somebody/SKILL.md"
test -s "$root/skills/somebody/references/profile.schema.json"
test ! -e "$work/Somebody/docs"
test ! -e "$work/Somebody/.agents"

# Xcode can embed absolute paths in the UI test runner and its debug symbols.
if LC_ALL=C grep -ralF -e "$PWD/" -e "$HOME/" -e "/var/folders/" "$work/Somebody/SimulatorAccess"; then
    echo "SimulatorAccess contains local build paths" >&2
    exit 1
fi

readme="$work/Somebody/README.md"
cmp "$(dirname "$0")/../README.md" "$readme"
sed -En 's/.*(src|srcset)="([^"]+)".*/\2/p' "$readme" > "$work/images"
test -s "$work/images"
while IFS= read -r image; do
    if [[ "$image" == https://* ]]; then
        continue
    fi
    test -s "$work/Somebody/$image"
    cmp "$(dirname "$0")/../$image" "$work/Somebody/$image"
done < "$work/images"

# plutil lists keys when a dictionary is extracted as raw text.
manifest="$root/Assets/Manifest.json"
{ printf '{"assets":'; cat "$manifest"; printf '}'; } | plutil -extract assets raw - > "$work/assets"
test -s "$work/assets"
while IFS= read -r name; do
    expected=$(plutil -extract "${name//./\\.}" raw "$manifest")
    actual=$(shasum -a 256 "$root/Assets/Media/$name")
    if [[ "${actual%% *}" != "$expected" ]]; then
        echo "Packaged media checksum failed for $name" >&2
        exit 1
    fi
done < "$work/assets"

cd "$work"
export DEVELOPER_DIR="$work/no-xcode"
"$installer" >/dev/null
cmp "$license" "$root/LICENSE"
for kind in dataset persona; do
    "$command" validate "$root/skills/somebody/references/$kind.json" --json > "$kind.json"
    test "$(plutil -extract status raw "$kind.json")" = valid
    test "$(plutil -extract summary.kind raw "$kind.json")" = "$kind"
done
for demo in minji six-clips; do
    "$command" validate "$work/Somebody/examples/$demo.json" --json > "$demo.json"
    test "$(plutil -extract status raw "$demo.json")" = valid
done
echo "Packaged installer, media, helper signature, README demos and skill examples passed"
