#!/bin/bash
# Шаг сборки: кладёт ipatool внутрь приложения и подписывает его той же подписью.
set -euo pipefail
HELPERS="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Helpers"
mkdir -p "$HELPERS"
cp -f "$SRCROOT/Vendor/ipatool" "$HELPERS/ipatool"
IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:--}"
[[ -n "$IDENTITY" ]] || IDENTITY="-"
TIMESTAMP="--timestamp=none"
[[ "$IDENTITY" != "-" && "$CONFIGURATION" == "Release" ]] && TIMESTAMP="--timestamp"
codesign --force --sign "$IDENTITY" --options runtime $TIMESTAMP \
  --identifier "$PRODUCT_BUNDLE_IDENTIFIER.ipatool" \
  --entitlements "$SRCROOT/Resources/ipatool.entitlements" "$HELPERS/ipatool"
