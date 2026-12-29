#!/usr/bin/env bash
set -euo pipefail

source_app="$1"
output="$2"
identity="$3"
script_dir="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/nee-dmg.XXXXXXXX")"
mount="$work/volume"
attached=0

detach_volume() {
  local attempt
  for attempt in {1..5}; do
    if hdiutil detach "$mount" >/dev/null; then
      attached=0
      return 0
    fi
    sleep 1
  done
  return 1
}

cleanup() {
  # A failed attach can still leave a writable filesystem in the staging directory.
  if (( attached )) && ! detach_volume; then
    echo "Could not detach $mount. Preserved $work." >&2
    exit 1
  fi
  rm -rf "$work"
}
trap cleanup EXIT

mkdir "$work/source"
ditto "$source_app" "$work/source/nee.app"
ln -s /Applications "$work/source/Applications"
hdiutil create -volname nee -srcfolder "$work/source" -fs HFS+ -format UDRW "$work/nee-rw.dmg"
attached=1
hdiutil attach -readwrite -noautoopen -nobrowse -mountpoint "$mount" "$work/nee-rw.dmg" >/dev/null
bash "$script_dir/layout_dmg.sh" "$mount" nee.app
detach_volume
hdiutil convert "$work/nee-rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$work/nee.dmg"
codesign --sign "$identity" "$work/nee.dmg"
codesign --verify "$work/nee.dmg"
hdiutil verify "$work/nee.dmg"

attached=1
hdiutil attach -readonly -noautoopen -nobrowse -mountpoint "$mount" "$work/nee.dmg" >/dev/null
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.background/background.png"
LC_ALL=C grep -aFq 'background.png' "$mount/.DS_Store"
codesign --verify --deep --strict "$mount/nee.app"
cmp "$source_app/Contents/_CodeSignature/CodeResources" "$mount/nee.app/Contents/_CodeSignature/CodeResources"
cmp "$source_app/Contents/MacOS/nee" "$mount/nee.app/Contents/MacOS/nee"
detach_volume
mv "$work/nee.dmg" "$output"
