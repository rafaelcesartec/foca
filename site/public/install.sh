#!/bin/bash
# Instala o Foca: curl -fsSL https://foca.rafaelcesar.com/install.sh | bash
# Para testar: FOCA_ZIP=<arquivo ou URL do Foca.zip> (o .sha256 vem ao lado), FOCA_APPS_DIR=<pasta>, FOCA_NO_OPEN=1.
set -euo pipefail

# Tudo dentro de main, chamada na última linha: um download cortado no meio não roda pela metade.
main() {
  [ "$(uname)" = Darwin ] || die "Foca runs on macOS only."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || die "Foca needs macOS 15 or newer."

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp" "${new:-$tmp}"' EXIT

  src=${FOCA_ZIP:-https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.zip}
  echo "Downloading Foca..."
  fetch "$src" "$tmp/Foca.zip" || die "download failed."
  fetch "$src.sha256" "$tmp/Foca.zip.sha256" || die "download of the checksum failed."

  expected=$(head -c 64 "$tmp/Foca.zip.sha256")
  actual=$(shasum -a 256 "$tmp/Foca.zip" | cut -d' ' -f1)
  [ "$expected" = "$actual" ] || die "checksum mismatch, nothing was installed."

  ditto -x -k "$tmp/Foca.zip" "$tmp/x"
  # O checksum vem do mesmo lugar que o zip; quem garante a origem é a assinatura do Developer ID do Foca.
  codesign --verify --deep --strict -R='identifier "app.foca.Foca" and anchor apple generic and certificate leaf[subject.OU] = "S49SZJJ32D"' "$tmp/x/Foca.app" \
    || die "invalid signature, nothing was installed."

  apps=${FOCA_APPS_DIR:-/Applications}
  [ -w "$apps" ] || { apps="$HOME/Applications"; mkdir -p "$apps"; }
  dest="$apps/Foca.app"

  # Fecha só o Foca que vai ser trocado.
  if pgrep -f "$dest/Contents/MacOS/Foca" >/dev/null; then
    echo "Quitting Foca..."
    osascript -e 'quit app "Foca"' >/dev/null 2>&1 || true
    for _ in $(seq 1 20); do pgrep -f "$dest/Contents/MacOS/Foca" >/dev/null || break; sleep 0.5; done
    ! pgrep -f "$dest/Contents/MacOS/Foca" >/dev/null || die "Foca is still open, quit it and run this again."
  fi

  new="$dest.new"
  rm -rf "$new"
  ditto "$tmp/x/Foca.app" "$new"
  rm -rf "$dest"
  mv "$new" "$dest"

  echo "Foca installed in $apps."
  [ -n "${FOCA_NO_OPEN:-}" ] || open "$dest"
}

die() { echo "Foca: $*" >&2; exit 1; }
fetch() { if [ -f "$1" ]; then cp "$1" "$2"; else curl -fsSL "$1" -o "$2"; fi; }

main "$@"
