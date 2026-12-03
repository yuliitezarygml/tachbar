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

# Подпись. Постоянный сертификат нужен, чтобы macOS не спрашивала разрешения
# (Автоматизация Finder/Terminal) заново после каждой пересборки.
SIGN_ID="TachBar Local Signing"
if security find-identity -p codesigning | grep -q "\"$SIGN_ID\""; then
    codesign --force --sign "$SIGN_ID" --identifier local.tachbar "$APP"
else
    echo "⚠️  Сертификат «$SIGN_ID» не найден: подпись без сертификата (разрешения будут спрашиваться после каждой сборки)"
    codesign --force --sign - "$APP"
fi

echo "Готово: $APP"
