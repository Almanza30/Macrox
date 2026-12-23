#!/bin/bash
# Genera build/Macrox.ipa para instalar con AltStore o SideStore.
# AltStore vuelve a firmar la app con el Apple ID de quien la instala; aquí solo se firma
# "ad hoc" con los permisos (Salud y el App Group del widget) para que AltStore los conserve.
set -euo pipefail
cd "$(dirname "$0")"
BUNDLE_ID=$(grep -m1 'APP_BUNDLE_ID = ' Macrox.xcodeproj/project.pbxproj | sed 's/.*= \(.*\);/\1/')
OUT=build
DD="$OUT/dd"
rm -rf "$OUT/Payload" "$OUT/Macrox.ipa" "$OUT/ent"
xcodebuild -project Macrox.xcodeproj -scheme Macrox -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  CODE_SIGNING_ALLOWED=NO build -quiet
mkdir -p "$OUT/Payload" "$OUT/ent"
APP="$OUT/Payload/Macrox.app"
cp -R "$DD/Build/Products/Release-iphoneos/Macrox.app" "$OUT/Payload/"
for f in Macrox MacroxWidget; do
  sed "s/\$(APP_BUNDLE_ID)/$BUNDLE_ID/g" "$f.entitlements" > "$OUT/ent/$f.entitlements"
done
codesign -f -s - --entitlements "$OUT/ent/MacroxWidget.entitlements" "$APP/PlugIns/MacroxWidgetExtension.appex"
codesign -f -s - --entitlements "$OUT/ent/Macrox.entitlements" "$APP"
(cd "$OUT" && zip -qry Macrox.ipa Payload)
rm -rf "$OUT/Payload" "$OUT/ent"
echo "Listo: $(pwd)/$OUT/Macrox.ipa"
