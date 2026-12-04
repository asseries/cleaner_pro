#!/usr/bin/env bash
# Cleaner Pro ni release rejimida yig'ib /Applications ga o'rnatadi.
# Ishlatish: ./tools/install.sh

set -euo pipefail
cd "$(dirname "$0")/.."

APP="Cleaner Pro.app"
SRC="build/macos/Build/Products/Release/$APP"
DST="/Applications/$APP"

echo "==> Release build…"
flutter build macos --release

echo "==> Ishlab turgan nusxani yopish…"
pkill -f "$DST/Contents/MacOS" 2>/dev/null || true

echo "==> /Applications ga ko'chirish…"
rm -rf "$DST"
cp -R "$SRC" "$DST"
xattr -dr com.apple.quarantine "$DST" 2>/dev/null || true

echo "==> Tayyor: $DST"
open "$DST"
