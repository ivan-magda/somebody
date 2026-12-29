#!/bin/bash
# Smoke the packaged executable without contacting CoreSimulator or requiring
# permission to change a device. Use an isolated home and an invalid toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."
bin="${1:-.build/Somebody/somebody}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export SOMEBODY_HOME="$work/home"
export DEVELOPER_DIR="$work/no-xcode"
profile=skills/somebody/references/dataset.json

"$bin" list --json > "$work/list.json"
test "$(plutil -extract status raw "$work/list.json")" = listed
test "$(plutil -extract devices json -o - "$work/list.json")" = '[]'
test ! -e "$SOMEBODY_HOME"

result=0
"$bin" delete "$PWD/$profile" --dry-run --json > "$work/preview.json" || result=$?
test "$result" = 1
test "$(plutil -extract status raw "$work/preview.json")" = failed
test "$(plutil -extract profilePath raw "$work/preview.json")" -ef "$profile"
test ! -e "$SOMEBODY_HOME"

"$bin" install --help >/dev/null
"$bin" validate --help >/dev/null
"$bin" validate "$profile" --json > "$work/plan.json"
test "$(plutil -extract status raw "$work/plan.json")" = valid
test "$(plutil -extract summary.counts.photos raw "$work/plan.json")" = 2
test ! -e "$SOMEBODY_HOME"

result=0
"$bin" install "$profile" --json > "$work/install.json" 2> "$work/progress" || result=$?
test "$result" = 1
test "$(plutil -extract status raw "$work/install.json")" = failed
test "$(plutil -extract stores.photos.confirmed raw "$work/install.json")" = 0
test -s "$work/progress"
if plutil -extract device json -o - "$work/install.json" >/dev/null 2>&1; then
    echo "Unexpected device before preflight" >&2
    exit 1
fi

result=0
"$bin" install "$profile" --clone --json > "$work/clone.json" 2> "$work/progress" || result=$?
test "$result" = 1
test "$(plutil -extract status raw "$work/clone.json")" = failed
grep -q 'Experimental --clone' "$work/progress"
plutil -extract warnings.0 raw "$work/clone.json" | grep -q 'Safari'
plutil -extract nextStep raw "$work/clone.json" | grep -q -- '--clone$'
echo "CLI checks passed"
