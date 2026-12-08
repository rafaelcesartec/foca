#!/bin/bash
# Instala o Foca: curl -fsSL https://foca.rafaelcesar.com/install.sh | bash
# A Aurora:       curl -fsSL https://foca.rafaelcesar.com/install.sh | bash -s aurora
# Para testar: FOCA_ZIP=<arquivo ou URL do zip> (o .sha256 vem ao lado), FOCA_APPS_DIR=<pasta>, FOCA_NO_OPEN=1.
set -euo pipefail

# Tudo dentro de main, chamada na última linha: um download cortado no meio não roda pela metade.
main() {
  [ "$(uname)" = Darwin ] || die "Foca runs on macOS only."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || die "Foca needs macOS 15 or newer."

  local base=https://github.com/rafaelcesartec/foca/releases
  case "${1:-}" in
    "") name="Foca"; id="app.foca.Foca"; zip="$base/latest/download/Foca.zip" ;;
    aurora) name="Foca (Aurora)"; id="app.foca.Foca.dev"; zip="$base/download/aurora-latest/FocaAurora.zip" ;;
    *) die "unknown channel '$1'. Use no argument for Foca, or 'aurora'." ;;
  esac

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT

  echo "Downloading $name..."
  fetch "${FOCA_ZIP:-$zip}" "$tmp/app.zip" || die "download failed."
  # A Aurora não tem o .sha256 ao lado: o SHA-256 dela vem no FocaAurora.json, o mesmo que o atualizador lê.
  if [ -z "${FOCA_ZIP:-}" ] && [ "${1:-}" = aurora ]; then
    fetch "${zip%.zip}.json" "$tmp/info" || die "download of the checksum failed."
    expected=$(sed -n 's/.*"sha256": *"\([0-9a-f]\{64\}\)".*/\1/p' "$tmp/info")
  else
    fetch "${FOCA_ZIP:-$zip}.sha256" "$tmp/info" || die "download of the checksum failed."
    expected=$(head -c 64 "$tmp/info")
  fi
  actual=$(shasum -a 256 "$tmp/app.zip" | cut -d' ' -f1)
  [ "$expected" = "$actual" ] || die "checksum mismatch, nothing was installed."

  ditto -x -k "$tmp/app.zip" "$tmp/x"
  [ -d "$tmp/x/$name.app" ] || die "$name.app is missing from the download, nothing was installed."
  # O checksum vem do mesmo lugar que o zip; quem garante a origem é a assinatura do Developer ID do Foca.
  codesign --verify --deep --strict -R="identifier \"$id\" and anchor apple generic and certificate leaf[subject.OU] = \"S49SZJJ32D\"" "$tmp/x/$name.app" \
    || die "invalid signature, nothing was installed."

  apps=${FOCA_APPS_DIR:-/Applications}
  [ -w "$apps" ] || { apps="$HOME/Applications"; mkdir -p "$apps"; }
  dest="$apps/$name.app"

  # Fecha só o app que vai ser trocado.
  if pgrep -f "$dest/Contents/MacOS/Foca" >/dev/null; then
    echo "Quitting $name..."
    osascript -e "quit app id \"$id\"" >/dev/null 2>&1 || true
    for _ in $(seq 1 20); do pgrep -f "$dest/Contents/MacOS/Foca" >/dev/null || break; sleep 0.5; done
    ! pgrep -f "$dest/Contents/MacOS/Foca" >/dev/null || die "$name is still open, quit it and run this again."
  fi

  # Entra já com o nome final: copiado como "Foca.app.new" e renomeado, o Spotlight (e a busca do Apps) o via como pasta por minutos.
  rm -rf "$dest"
  mv "$tmp/x/$name.app" "$dest"

  echo "$name installed in $apps."
  [ -n "${FOCA_NO_OPEN:-}" ] || open "$dest"
}

die() { echo "Foca: $*" >&2; exit 1; }
fetch() { if [ -f "$1" ]; then cp "$1" "$2"; else curl -fsSL "$1" -o "$2"; fi; }

main "$@"
