#!/bin/bash
# Сборка TachBar.app. Использование: scripts/build.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/TachBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/TachBar" "$APP/Contents/MacOS/TachBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Локальная подпись без сертификата, чтобы macOS спокойно запускала приложение.
codesign --force --sign - "$APP"

echo "Готово: $APP"
