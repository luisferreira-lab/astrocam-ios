#!/usr/bin/env bash
# Compila assinado e instala no iPhone conectado (cabo ou mesma rede, já pareado no Xcode).
# Requer Config/Local.xcconfig com DEVELOPMENT_TEAM = <Team ID> (Xcode → Settings → Accounts).
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
[ -f Config/Local.xcconfig ] || { echo "Falta Config/Local.xcconfig com DEVELOPMENT_TEAM"; exit 1; }
DEV=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /physical/ && /(available|connected)/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F-]{25,}$/) {print $i; exit}}')
[ -n "$DEV" ] || { echo "Nenhum iPhone disponível (conecte o cabo e confie neste Mac)"; xcrun devicectl list devices; exit 1; }
xcodebuild -project AstroCam.xcodeproj -scheme AstroCam -configuration Debug \
  -destination "id=$DEV" -derivedDataPath build/dd -allowProvisioningUpdates build | tail -3
APP=build/dd/Build/Products/Debug-iphoneos/AstroCam.app
xcrun devicectl device install app --device "$DEV" "$APP"
xcrun devicectl device process launch --device "$DEV" com.luisferreira.astrocam || true
bash tools/renew.sh --sync   # a renovação automática passa a usar esta versão
