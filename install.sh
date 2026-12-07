#!/bin/bash
# tortillaPress installer / updater. Same command installs and updates:
#   curl -fsSL https://raw.githubusercontent.com/tortillastudio/releases/bastarda/install.sh | bash
set -euo pipefail

# Everything lives in main() so a cut-off download of this script runs nothing.
main() {

REPO="tortillastudio/releases"
PROJECT="bastarda"
APP_NAME="tortillaPress.app"
DEST_DIR="${TP_DEST:-$HOME/Applications}"
URL="${TP_URL:-https://github.com/$REPO/releases/download/$PROJECT-latest/tortillaPress.zip.enc}"

say()  { printf '\033[1m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "tortillaPress solo funciona en macOS."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

KEY_FILE="${TP_KEY_FILE:-$HOME/.tortillapress/$PROJECT.key}"
TP_KEY="${TP_KEY:-}"
KEY_SAVED=""
if [ -z "$TP_KEY" ] && [ -f "$KEY_FILE" ]; then TP_KEY="$(cat "$KEY_FILE")"; KEY_SAVED=1; fi
if [ -z "$TP_KEY" ]; then
  # read from the terminal: stdin is the script itself under `curl | bash`
  printf 'Clave de instalación: ' >/dev/tty
  IFS= read -rs TP_KEY </dev/tty
  printf '\n' >/dev/tty
fi
TP_KEY="$(printf '%s' "$TP_KEY" | tr -d '[:space:]')"   # pasted keys often carry spaces
export TP_KEY

say "Descargando tortillaPress..."
curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 --progress-bar -o "$TMP/app.zip.enc" "$URL" \
  || fail "No se pudo descargar $URL (revisa tu conexión)."

say "Verificando..."
if ! openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 \
     -in "$TMP/app.zip.enc" -out "$TMP/app.zip" -pass env:TP_KEY 2>/dev/null; then
  [ -n "$KEY_SAVED" ] && rm -f "$KEY_FILE"
  fail "Clave incorrecta (o descarga dañada). Vuelve a correr el comando."
fi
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
# the signature covers every file: fails on a corrupt or partial app, before we touch the old one
codesign --verify --deep "$TMP/new/$APP_NAME" >/dev/null 2>&1 || fail "La app descargada está dañada. No se cambió nada."

if pgrep -f "$APP_NAME/Contents/MacOS" >/dev/null 2>&1; then
  say "Cerrando tortillaPress..."
  osascript -e 'tell application "tortillaPress" to quit' >/dev/null 2>&1 || true
  sleep 2
  pkill -f "$APP_NAME/Contents/MacOS" >/dev/null 2>&1 || true
fi

# remember the key so updates don't ask again
mkdir -p "$(dirname "$KEY_FILE")"
(umask 077; printf '%s' "$TP_KEY" > "$KEY_FILE")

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
[ -n "${TP_NO_OPEN:-}" ] || open "$TARGET"
}

main "$@"
