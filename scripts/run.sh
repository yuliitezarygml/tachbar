#!/bin/bash
# Пересобрать и перезапустить TachBar.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build.sh "${1:-debug}"
pkill -x TachBar 2>/dev/null || true
sleep 0.5
open build/TachBar.app
echo "TachBar запущен. Логи: log stream --predicate 'process == \"TachBar\"'"
