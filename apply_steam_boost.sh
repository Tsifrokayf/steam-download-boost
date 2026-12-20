#!/usr/bin/env bash
set -euo pipefail

MODE="http1"
STEAM_DIR=""

for arg in "$@"; do
  case "$arg" in
    --http2) MODE="http2" ;;
    --revert) MODE="revert" ;;
    --steam-dir=*) STEAM_DIR="${arg#*=}" ;;
    -h|--help)
      echo "Usage: $0 [--http2 | --revert] [--steam-dir=/path/to/steam]"
      exit 0
      ;;
  esac
done

if [ -z "$STEAM_DIR" ]; then
  for cand in "$HOME/.steam/steam" "$HOME/.local/share/Steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
    if [ -d "$cand" ]; then
      STEAM_DIR="$cand"
      break
    fi
  done
fi

if [ -z "$STEAM_DIR" ] || [ ! -d "$STEAM_DIR" ]; then
  echo "Ошибка: не найдена папка Steam. Укажите вручную: $0 --steam-dir=/path/to/Steam"
  exit 1
fi

CFG="$STEAM_DIR/steam_dev.cfg"
BAK="$STEAM_DIR/steam_dev.cfg.bak"

echo "Папка Steam: $STEAM_DIR"

if [ "$MODE" = "revert" ]; then
  if [ -f "$BAK" ]; then
    mv -f "$BAK" "$CFG"
    echo "Восстановлен исходный $CFG из бэкапа."
  elif [ -f "$CFG" ]; then
    rm -f "$CFG"
    echo "Удалён $CFG — возвращены стандартные настройки Steam."
  else
    echo "Файл $CFG не найден."
  fi
  exit 0
fi

if [ -f "$CFG" ] && [ ! -f "$BAK" ]; then
  cp "$CFG" "$BAK"
  echo "Создан бэкап: $BAK"
fi

if [ "$MODE" = "http1" ]; then
  cat > "$CFG" <<'EOF'
@ForceContentServerType SteamCache
@cMaxContentServersToRequest 40
@cDefaultInitialDownloadSources 16
@cMaxInitialDownloadSources 24
@fMinDataRateToAttemptTwoConnectionsMbps 0.1
@fDownloadRateImprovementToAddAnotherConnection 0.01
@nClientDownloadEnableHTTP2PlatformLinux 0
EOF
else
  cat > "$CFG" <<'EOF'
@ForceContentServerType SteamCache
@cMaxContentServersToRequest 40
@cDefaultInitialDownloadSources 16
@cMaxInitialDownloadSources 24
@fMinDataRateToAttemptTwoConnectionsMbps 0.1
@fDownloadRateImprovementToAddAnotherConnection 0.01
@nClientDownloadEnableHTTP2PlatformLinux 1
@nClientDownloadInitWindowSizeHTTP2Stream 8000000
@nClientDownloadInitWindowSizeHTTP2Connection 32000000
EOF
fi

echo "Записано в $CFG:"
cat "$CFG"
echo "Перезапустите Steam, чтобы изменения вступили в силу."
