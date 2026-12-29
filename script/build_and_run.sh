#!/usr/bin/env bash
# usage: build_and_run.sh [run|install|package]
# run builds dist/nee.app and opens it. install also copies it to /Applications and opens that copy.
# package builds release NEE_VERSION into dist/nee-macos.{dmg,zip} with a signed dist/appcast.xml, and opens nothing.
set -euo pipefail

MODE="${1:-run}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/nee.app"
INSTALLED_APP="/Applications/nee.app"
APP_NAME="nee."
BUNDLE_ID="work.hayashigoto.nee"
MIN_SYSTEM_VERSION="26.0"
APP_VERSION="${NEE_VERSION:-0.0.0}"
APP_VERSION="${APP_VERSION#v}"
CONFIGURATION="debug"
RELEASES_URL="https://github.com/hayashiii-ghub/nee/releases"
SPARKLE_PUBLIC_ED_KEY="+/Yw2/TOUjKIkXQhtfUdx9lbtDrhb0LgCwcZdtpQs4M="
# The matching private key stays in the login Keychain under this account. Never export or log it.
SPARKLE_KEYCHAIN_ACCOUNT="work.hayashigoto.nee"
# macOS ties the Microphone and Accessibility grants to the signature. This self-signed certificate keeps
# it the same from build to build; an ad-hoc signature changes with every build and loses the grants.
SIGNING_IDENTITY="${NEE_CODESIGN_IDENTITY:-nee Code Signing}"
source "$ROOT_DIR/script/engine_version.sh"
SPARKLE_FRAMEWORK="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"

case "$MODE" in
  run|install) ;;
  package)
    # Sparkle compares versions, and 0.0.0 is what unversioned development builds carry.
    if [[ ! "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || "$APP_VERSION" == "0.0.0" ]]; then
      echo "usage: NEE_VERSION=v1.0.0 $0 package" >&2
      exit 2
    fi
    CONFIGURATION="release"
    APP_BUNDLE="$ROOT_DIR/dist/package/nee.app"
    ;;
  *)
    echo "usage: $0 [run|install|package]" >&2
    exit 2
    ;;
esac
APP_CONTENTS="$APP_BUNDLE/Contents"

if [[ "$SIGNING_IDENTITY" == "-" || "$(security find-identity -p codesigning)" != *"\"$SIGNING_IDENTITY\""* ]]; then
  if [[ "$MODE" == "package" ]]; then
    echo "signing identity \"$SIGNING_IDENTITY\" is not in the Keychain; a release signed without it would reset everyone's permissions" >&2
    exit 1
  fi
  SIGNING_IDENTITY="-"
fi
if [[ ! -x "$ENGINE_DIR/crispasr" || ! -f "$ENGINE_DIR/libc2pa_c.dylib" ]]; then
  echo "CrispASR $CRISPASR_VERSION not found. Run make engine first." >&2
  exit 1
fi

cd "$ROOT_DIR"
reader="$ROOT_DIR/Assets/Chibi"
verify_reader() (
  cd "$1"
  shasum -a 256 -c <<'CHECKSUMS'
36dbd4235ba07efde1f88e70f553403b04a0d964892d21afbcdb28f41bcd3bd8  LICENSE
15a4f4fc0bd63a1983f09e8d2a60114ab578ecfccf492363de765bb25e573b30  bright-110240-q4.gguf
4b64f5a393befc4a55faae462c1779041dd515c5d774cba310dd8a785077c391  chibi_tts_bg.wasm
b167491f258bf1a12493842a919d1a2ff9a46ab7334948e08bce759f34867327  chibi_tts_simd.wasm
da469c7ad05fd09d17d74dfc63ae5a3868f228a9229c6eef6245c751afac0e26  chibi_yomi_bg.wasm
45e7af793182cd15bff2228f68c7072bb25a28f70096d4963dc4af5996d0585f  chibi_yomi_simd.wasm
da021947224fce821da622d2cc5225c411049d9fdbe059697ad0a904bea40b6f  reader.js
81fe65501b38d1428b8b23b721163d4cd80a2add9789f30fa1b66f799c0e5c3e  words.tsv
a3257c28c7c8666c9918bcd59e9865098d94382af58bb515198816bade85a873  yomi-int4.gguf
CHECKSUMS
)
verify_reader "$reader"
swift build -c "$CONFIGURATION"
BUILD_BINARY="$(swift build -c "$CONFIGURATION" --show-bin-path)/nee"

if [[ "$MODE" != "package" ]]; then
  # Both copies share the shortcut and the engine port, so neither may keep running.
  pkill -f '^/.*/nee[.]app/Contents/(MacOS/nee( |$)|Helpers/crispasr --server )' >/dev/null 2>&1 || true
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_CONTENTS/MacOS" "$APP_CONTENTS/Helpers" "$APP_CONTENTS/Frameworks" "$APP_CONTENTS/Resources/crispasr"
cp "$BUILD_BINARY" "$APP_CONTENTS/MacOS/nee"
# SwiftPM links Sparkle by @rpath but leaves the bundle's Frameworks folder off the search path.
ditto "$SPARKLE_FRAMEWORK" "$APP_CONTENTS/Frameworks/Sparkle.framework"
codesign --remove-signature "$APP_CONTENTS/MacOS/nee" >/dev/null 2>&1 || true
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_CONTENTS/MacOS/nee"
# crispasr loads libc2pa_c.dylib from its own folder.
cp "$ENGINE_DIR/crispasr" "$ENGINE_DIR/libc2pa_c.dylib" "$APP_CONTENTS/Helpers/"
cp "$ENGINE_DIR/LICENSE" "$ENGINE_DIR/THIRD_PARTY_NOTICES.txt" "$APP_CONTENTS/Resources/crispasr/"
cp "$ROOT_DIR"/Assets/MenuBar{,Recording,Transcribing,Reading,Paused,Copied}Template.svg "$ROOT_DIR/LICENSE" "$ROOT_DIR/THIRD_PARTY_NOTICES.md" "$APP_CONTENTS/Resources/"
cp "$ROOT_DIR/site/public/nee/nee-wordmark.svg" "$APP_CONTENTS/Resources/"
mkdir -p "$APP_CONTENTS/Resources/skills/nee-speak" "$APP_CONTENTS/Resources/AgentMarks"
cp "$ROOT_DIR/skills/nee-speak/SKILL.md" "$APP_CONTENTS/Resources/skills/nee-speak/"
cp "$ROOT_DIR"/Assets/AgentMarks/{codex,claude,grok,antigravity}.svg "$APP_CONTENTS/Resources/AgentMarks/"
mkdir -p "$APP_CONTENTS/Resources/Chibi"
cp "$reader"/{reader.js,chibi_{tts,yomi}_{bg,simd}.wasm,bright-110240-q4.gguf,yomi-int4.gguf,words.tsv,LICENSE} \
  "$APP_CONTENTS/Resources/Chibi/"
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
  <string>$APP_NAME</string>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>nee</string>
  <key>SUBundleName</key>
  <string>$APP_NAME</string>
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
  <key>SUFeedURL</key>
  <string>$RELEASES_URL/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key>
  <string>$SPARKLE_PUBLIC_ED_KEY</string>
  <key>SUScheduledCheckInterval</key>
  <integer>21600</integer>
  <key>SUEnableAutomaticChecks</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>LSUIElement</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>$APP_NAME listens while you dictate and turns what you say into text on this Mac.</string>
  <key>NSAppTransportSecurity</key>
  <dict>
    <key>NSAllowsLocalNetworking</key>
    <true/>
  </dict>
</dict>
</plist>
PLIST

# Finder uses the localized name only when the base CFBundleDisplayName matches the filename.
for language in en ja; do
  locale_dir="$APP_CONTENTS/Resources/$language.lproj"
  mkdir -p "$locale_dir"
  printf '"CFBundleDisplayName" = "%s";\n' "$APP_NAME" > "$locale_dir/InfoPlist.strings"
done

for target in "$APP_CONTENTS/Helpers/libc2pa_c.dylib" "$APP_CONTENTS/Helpers/crispasr" "$APP_BUNDLE"; do
  codesign --force --sign "$SIGNING_IDENTITY" "$target"
done
codesign --verify --deep --strict "$APP_BUNDLE"

case "$MODE" in
  install)
    rm -rf "$INSTALLED_APP"
    ditto "$APP_BUNDLE" "$INSTALLED_APP"
    /usr/bin/open "$INSTALLED_APP"
    ;;
  run)
    /usr/bin/open -n "$APP_BUNDLE"
    ;;
  package)
    DMG_PATH="$ROOT_DIR/dist/nee-macos.dmg"
    ZIP_PATH="$ROOT_DIR/dist/nee-macos.zip"
    APPCAST_PATH="$ROOT_DIR/dist/appcast.xml"
    work_dir="$(mktemp -d)"
    trap 'rm -rf "$work_dir"' EXIT
    rm -f "$ZIP_PATH" "$APPCAST_PATH"
    COPYFILE_DISABLE=1 ditto -c -k --keepParent --norsrc --noextattr --noqtn --noacl "$APP_BUNDLE" "$ZIP_PATH"
    ditto -x -k "$ZIP_PATH" "$work_dir/check"
    codesign --verify --deep --strict "$work_dir/check/nee.app"
    verify_reader "$work_dir/check/nee.app/Contents/Resources/Chibi"
    bash "$ROOT_DIR/script/create_dmg.sh" "$work_dir/check/nee.app" "$DMG_PATH" "$SIGNING_IDENTITY"
    # generate_appcast describes every archive in a folder, so it gets one holding only this zip.
    mkdir "$work_dir/archives"
    cp "$ZIP_PATH" "$work_dir/archives/"
    "$ROOT_DIR/.build/artifacts/sparkle/Sparkle/bin/generate_appcast" \
      --account "$SPARKLE_KEYCHAIN_ACCOUNT" \
      --download-url-prefix "$RELEASES_URL/download/v$APP_VERSION/" \
      --link "$RELEASES_URL" \
      --maximum-deltas 0 \
      -o "$APPCAST_PATH" \
      "$work_dir/archives"
    [[ -f "$APPCAST_PATH" ]] || { echo "generate_appcast did not write $APPCAST_PATH" >&2; exit 1; }
    echo "$DMG_PATH"
    echo "$ZIP_PATH"
    echo "$APPCAST_PATH"
    ;;
esac
