#!/bin/bash
# Готовит программу к раздаче: сборка для Apple Silicon и Intel, подпись Developer ID,
# проверка Apple (нотаризация) и образ build/IPA-Copy-<версия>.dmg.
#
#   SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE=<профиль notarytool> Scripts/release.sh
#
# Профиль создаётся один раз: xcrun notarytool store-credentials <профиль>
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?укажите сертификат Developer ID Application (имя или отпечаток)}"
: "${NOTARY_PROFILE:?укажите профиль notarytool}"

Scripts/fetch-ipatool.sh
xcodegen generate -q
OUT=build/release; rm -rf "$OUT"; mkdir -p "$OUT"
xcodebuild -quiet -project IPACopy.xcodeproj -scheme IPACopy -configuration Release -derivedDataPath build/rel \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="$SIGN_IDENTITY" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" build
APP="$OUT/IPA Copy.app"
ditto "build/rel/Build/Products/Release/IPA Copy.app" "$APP"
codesign --verify --deep --strict "$APP"
# В раздаче не должно быть путей к домашней папке сборщика
if grep -rqaF "$HOME" "$APP"; then echo "В программе остались пути к $HOME" >&2; exit 1; fi

notarize() {
  local LOG; LOG="$(xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1)"
  grep -q 'status: Accepted' <<<"$LOG" || { echo "$LOG" >&2; exit 1; }
}
ditto -c -k --keepParent "$APP" "$OUT/app.zip"
notarize "$OUT/app.zip"; rm "$OUT/app.zip"
xcrun stapler staple -q "$APP"

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="build/IPA-Copy-$VERSION.dmg"; STAGE="$OUT/dmg"; mkdir "$STAGE"
ditto "$APP" "$STAGE/IPA Copy.app"; ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "IPA Copy" -srcfolder "$STAGE" -format ULMO "$DMG"
codesign --sign "$SIGN_IDENTITY" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple -q "$DMG"
rm -rf "$STAGE"
echo "$DMG"; shasum -a 256 "$DMG"
