#!/usr/bin/env bash
# usage: build_and_run.sh [run|install]
# run builds dist/nee.app and opens it. install also copies it to /Applications and opens that copy.
set -euo pipefail

MODE="${1:-run}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/nee.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
INSTALLED_APP="/Applications/nee.app"
BUNDLE_ID="work.hayashigoto.nee"
MIN_SYSTEM_VERSION="26.0"
APP_VERSION="${NEE_VERSION:-0.0.0}"
ENGINE_DIR="$ROOT_DIR/vendor/crispasr"

if [[ "$MODE" != "run" && "$MODE" != "install" ]]; then
  echo "usage: $0 [run|install]" >&2
  exit 2
fi
if [[ ! -x "$ENGINE_DIR/crispasr" ]]; then
  echo "Speech engine not found. Run script/fetch_engine.sh first." >&2
  exit 1
fi

cd "$ROOT_DIR"
swift build
BUILD_BINARY="$(swift build --show-bin-path)/nee"

# Both copies share the shortcut and the engine port, so neither may keep running.
pkill -f "/nee.app/Contents/" >/dev/null 2>&1 || true

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_CONTENTS/MacOS" "$APP_CONTENTS/Helpers" "$APP_CONTENTS/Resources/crispasr"
cp "$BUILD_BINARY" "$APP_CONTENTS/MacOS/nee"
# crispasr loads libc2pa_c.dylib from its own folder.
cp "$ENGINE_DIR/crispasr" "$ENGINE_DIR/libc2pa_c.dylib" "$APP_CONTENTS/Helpers/"
cp "$ENGINE_DIR/LICENSE" "$ENGINE_DIR/THIRD_PARTY_NOTICES.txt" "$APP_CONTENTS/Resources/crispasr/"
cp "$ROOT_DIR/Assets/MenuBarTemplate.svg" "$APP_CONTENTS/Resources/"
xcrun actool "$ROOT_DIR/Assets/nee.icon" \
  --compile "$APP_CONTENTS/Resources" \
  --platform macosx \
  --minimum-deployment-target "$MIN_SYSTEM_VERSION" \
  --app-icon nee \
  --output-partial-info-plist "$APP_CONTENTS/Resources/neeIcon.plist" >/dev/null

cat >"$APP_CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>nee</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>nee</string>
  <key>CFBundleDisplayName</key>
  <string>nee</string>
  <key>CFBundleIconFile</key>
  <string>nee.icns</string>
  <key>CFBundleIconName</key>
  <string>nee</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$APP_VERSION</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>LSUIElement</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>nee listens while you dictate and turns what you say into text on this Mac.</string>
  <key>NSAppTransportSecurity</key>
  <dict>
    <key>NSAllowsLocalNetworking</key>
    <true/>
  </dict>
</dict>
</plist>
PLIST

for target in "$APP_CONTENTS/Helpers/libc2pa_c.dylib" "$APP_CONTENTS/Helpers/crispasr" "$APP_BUNDLE"; do
  codesign --force --sign "${NEE_CODESIGN_IDENTITY:--}" "$target"
done
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ "$MODE" == "install" ]]; then
  rm -rf "$INSTALLED_APP"
  ditto "$APP_BUNDLE" "$INSTALLED_APP"
  /usr/bin/open "$INSTALLED_APP"
else
  /usr/bin/open -n "$APP_BUNDLE"
fi
