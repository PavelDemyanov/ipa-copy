#!/bin/bash
# Скачивает ipatool с GitHub его автора, сверяет контрольные суммы и собирает один файл
# для Apple Silicon и Intel. Чужая сборка в репозитории не хранится.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=2.8.2
SHA_arm64=58927ff16dab44315943d5c72daba43a5912cb239fc7872ee51ff0cd707c7240
SHA_amd64=25031afaeae85678a41bfe2c53322fd8c182c9f365673f62bddf28b7832990fd

STAMP="Vendor/ipatool.version"
if [[ -x Vendor/ipatool && "$(cat "$STAMP" 2>/dev/null)" == "$VERSION" ]]; then
  echo "ipatool $VERSION уже на месте"; exit 0
fi

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir -p Vendor
for ARCH in arm64 amd64; do
  curl -fsSL --retry 3 -o "$WORK/$ARCH.tar.gz" \
    "https://github.com/majd/ipatool/releases/download/v$VERSION/ipatool-$VERSION-macos-$ARCH.tar.gz" &
done
wait
for ARCH in arm64 amd64; do
  SUM="SHA_$ARCH"
  echo "${!SUM}  $WORK/$ARCH.tar.gz" | shasum -a 256 -c - >/dev/null || { echo "Контрольная сумма ipatool ($ARCH) не совпала" >&2; exit 1; }
  tar -xzf "$WORK/$ARCH.tar.gz" -C "$WORK"
done
lipo -create "$WORK/bin/ipatool-$VERSION-macos-arm64" "$WORK/bin/ipatool-$VERSION-macos-amd64" -output Vendor/ipatool
chmod 755 Vendor/ipatool
echo "$VERSION" > "$STAMP"
echo "ipatool $VERSION готов"
