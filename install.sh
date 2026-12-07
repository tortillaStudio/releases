#!/bin/bash
# tortillaPress installer / updater. Same command installs and updates:
#   curl -fsSL https://raw.githubusercontent.com/tortillastudio/releases/bastarda/install.sh | bash
set -euo pipefail

REPO="tortillastudio/releases"
PROJECT="bastarda"
APP_NAME="tortillaPress.app"
DEST_DIR="${TP_DEST:-$HOME/Applications}"
URL="${TP_URL:-https://github.com/$REPO/releases/download/$PROJECT-latest/tortillaPress.zip}"

say()  { printf '\033[1m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "tortillaPress solo funciona en macOS."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "Descargando tortillaPress..."
curl -fL --retry 3 --retry-delay 2 --progress-bar -o "$TMP/app.zip" "$URL" \
  || fail "No se pudo descargar $URL (revisa tu conexión)."

say "Verificando..."
ditto -x -k "$TMP/app.zip" "$TMP/new" || fail "El archivo descargado está dañado."
[ -d "$TMP/new/$APP_NAME" ] || fail "El archivo descargado no contiene $APP_NAME."
BIN="$(ls "$TMP/new/$APP_NAME/Contents/MacOS" | head -1)"
[ -x "$TMP/new/$APP_NAME/Contents/MacOS/$BIN" ] || fail "La app descargada está incompleta."

# The app is built for Intel; Apple Silicon Macs need Rosetta to run it.
if [ "$(uname -m)" = "arm64" ] && ! /usr/bin/pgrep -q oahd; then
  say "Instalando Rosetta (necesario en Macs Apple Silicon)..."
  softwareupdate --install-rosetta --agree-to-license >/dev/null 2>&1 \
    || fail "No se pudo instalar Rosetta. Corre: softwareupdate --install-rosetta"
fi

# Quarantine is only set by browsers/AirDrop/Mail, not curl; strip anyway for safety.
xattr -dr com.apple.quarantine "$TMP/new/$APP_NAME" 2>/dev/null || true
codesign --force --deep -s - "$TMP/new/$APP_NAME" >/dev/null 2>&1 || true

if pgrep -f "$APP_NAME/Contents/MacOS" >/dev/null 2>&1; then
  say "Cerrando tortillaPress..."
  osascript -e 'tell application "tortillaPress" to quit' >/dev/null 2>&1 || true
  sleep 2
  pkill -f "$APP_NAME/Contents/MacOS" >/dev/null 2>&1 || true
fi

mkdir -p "$DEST_DIR"
TARGET="$DEST_DIR/$APP_NAME"
BACKUP="$DEST_DIR/.${APP_NAME}.bak"
rm -rf "$BACKUP"
[ -d "$TARGET" ] && mv "$TARGET" "$BACKUP"

if ! mv "$TMP/new/$APP_NAME" "$TARGET"; then
  [ -d "$BACKUP" ] && mv "$BACKUP" "$TARGET"
  fail "No se pudo instalar. Se restauró la versión anterior."
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$TARGET/Contents/Info.plist" 2>/dev/null || echo '?')"
say "Listo: tortillaPress $VERSION instalada en $TARGET"
open "$TARGET"
