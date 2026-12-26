#!/usr/bin/env bash
# Renovação automática da assinatura gratuita (7 dias) do AstroCam.
# O launchd chama a cada 2 h; o script só age quando a última renovação tem 6 dias ou mais,
# e tenta de novo a cada 2 h até conseguir (o perfil vence no 7º dia).
# Uso: tools/renew.sh --setup   (copia projeto+script para fora de ~/Documents e agenda no launchd)
#      tools/renew.sh --force   (renova agora)
# O launchd não pode ler ~/Documents (privacidade do macOS), por isso roda da cópia em Application Support.
set -uo pipefail
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
BUNDLE=com.luisferreira.astrocam
STATE="$HOME/Library/Application Support/astrocam-renew"
LOG="$STATE/renew.log"
INTERVAL_DAYS=6
ROOT="$STATE/src"
LABEL=com.luisferreira.astrocam-renew
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
mkdir -p "$STATE"

if [ "${1:-}" = "--setup" ] || [ "${1:-}" = "--sync" ]; then
  REPO="$(cd "$(dirname "$0")/.." && pwd)"
  rsync -a --delete --exclude build --exclude .git --exclude AstroCam.xcodeproj "$REPO/" "$ROOT/"
  cp "$REPO/tools/renew.sh" "$STATE/renew.sh"; chmod +x "$STATE/renew.sh"
  [ "$1" = "--sync" ] && { echo "cópia de renovação atualizada"; exit 0; }
  cat >"$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$STATE/renew.sh</string></array>
  <key>StartInterval</key><integer>7200</integer>
  <key>RunAtLoad</key><true/>
</dict></plist>
PL
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
  echo "agendado: $LABEL (verifica a cada 2 h, renova a cada $INTERVAL_DAYS dias). Log: $LOG"
  exit 0
fi
exec >>"$LOG" 2>&1

notify() { osascript -e "display notification \"$1\" with title \"AstroCam\" sound name \"Basso\"" >/dev/null 2>&1 || true; }
log() { echo "$(date '+%F %T') $*"; }

last=$(cat "$STATE/last_ok" 2>/dev/null || echo 0)
age=$(( ($(date +%s) - last) / 86400 ))
if [ "${1:-}" != "--force" ] && [ "$age" -lt "$INTERVAL_DAYS" ]; then exit 0; fi
log "renovando (última há $age dias)"

DEV=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /physical/ && /(available|connected)/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F-]{25,}$/) {print $i; exit}}')
if [ -z "$DEV" ]; then
  log "iPhone não encontrado"
  # só incomoda quando já está perto de vencer
  [ "$age" -ge "$INTERVAL_DAYS" ] && [ "$last" != 0 ] && notify "Não achei o iPhone para renovar o app. Deixe-o na mesma rede Wi-Fi e desbloqueado."
  exit 1
fi

# apaga o perfil antigo deste app para a Apple emitir um novo (válido por mais 7 dias)
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
for f in "$PROFILES"/*.mobileprovision; do
  [ -f "$f" ] || continue
  if security cms -D -i "$f" 2>/dev/null | grep -q "\.$BUNDLE<"; then rm -f "$f"; log "perfil antigo removido: $(basename "$f")"; fi
done

cd "$ROOT"
[ -d AstroCam.xcodeproj ] || xcodegen generate
if ! xcodebuild -project AstroCam.xcodeproj -scheme AstroCam -configuration Debug -destination 'generic/platform=iOS' \
     -derivedDataPath build/dd -allowProvisioningUpdates build >"$STATE/build.log" 2>&1; then
  log "falha na compilação (ver build.log)"; notify "Falha ao compilar o AstroCam para renovar. Veja o log."; exit 1
fi
if ! xcrun devicectl device install app --device "$DEV" build/dd/Build/Products/Debug-iphoneos/AstroCam.app >"$STATE/install.log" 2>&1; then
  log "falha na instalação (ver install.log)"; notify "Não consegui instalar o AstroCam no iPhone. Desbloqueie o aparelho; tento de novo em 2 h."; exit 1
fi

exp=$(for f in "$PROFILES"/*.mobileprovision; do security cms -D -i "$f" 2>/dev/null | grep -q "\.$BUNDLE<" && security cms -D -i "$f" | plutil -extract ExpirationDate raw -o - -; done | head -1)
date +%s >"$STATE/last_ok"
log "ok — novo perfil vence em $exp"
notify "AstroCam renovado. Vale até $exp."
