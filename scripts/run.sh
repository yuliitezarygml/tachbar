#!/bin/bash
# Пересобрать, установить в ~/Applications и перезапустить TachBar.
# Постоянное место нужно для автозапуска при входе в систему.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build.sh "${1:-release}"

DEST="$HOME/Applications/TachBar.app"
pkill -x TachBar 2>/dev/null || true
sleep 0.5
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto build/TachBar.app "$DEST"
open "$DEST"
echo "TachBar установлен в $DEST и запущен."
echo "Настройки: ~/.config/tachbar/config.json"
echo "Логи: log stream --predicate 'process == \"TachBar\"'"
