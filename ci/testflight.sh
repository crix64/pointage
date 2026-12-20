#!/bin/bash
# ci/testflight.sh
# Archive l'app (signature ad hoc : aucun certificat créé, l'App Group reste dans l'archive),
# vérifie l'App Group, puis envoie sur TestFlight (Apple signe à l'envoi).
# Même méthode que Filtre Appels. Utilisé par GitHub Actions et Codemagic.
#
# Variables nécessaires : ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64
# Facultatif : BUILD_NUMBER (par défaut : minutes depuis 1970, commun à GitHub et Codemagic)
set -uo pipefail

: "${ASC_KEY_ID:=}" "${ASC_ISSUER_ID:=}" "${ASC_KEY_P8_BASE64:=}"
if [ -z "$ASC_KEY_ID" ] || [ -z "$ASC_ISSUER_ID" ] || [ -z "$ASC_KEY_P8_BASE64" ]; then
  echo "::error::Secrets ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_P8_BASE64 manquants."
  exit 1
fi

WORK="${RUNNER_TEMP:-/tmp}/pointage-ci"
rm -rf "$WORK" && mkdir -p "$WORK/keys"
KEY="$WORK/keys/AuthKey_$ASC_KEY_ID.p8"
echo "$ASC_KEY_P8_BASE64" | base64 --decode > "$KEY"
AUTH=(-allowProvisioningUpdates
      -authenticationKeyPath "$KEY"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")

BUILD_NUMBER="${BUILD_NUMBER:-$(( $(date +%s) / 60 ))}"
ARCHIVE="$WORK/Pointage.xcarchive"
echo "Numéro de build : $BUILD_NUMBER"

# Vérifie que l'app et le widget portent bien l'App Group.
check_groups() {
  local app="$1" label="$2"
  for b in "$app" "$app/PlugIns/PointageWidget.appex"; do
    echo "== $(basename "$b") $label"
    codesign -d --entitlements - --xml "$b" 2>/dev/null | plutil -p - | grep -A2 application-groups \
      || { echo "::error::$(basename "$b") : pas d'App Group ($label)"; return 1; }
  done
}

echo "### Archive (signature ad hoc)"
xcodebuild archive \
  -project Pointage.xcodeproj \
  -scheme Pointage \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  "${AUTH[@]}" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="-" \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  PROVISIONING_PROFILE_SPECIFIER="" \
  PROVISIONING_PROFILE="" \
  > "$WORK/archive.log" 2>&1
STATUS=$?
grep -E "error:|warning: .*(provision|sign|App Group)|\*\* ARCHIVE" "$WORK/archive.log" | sort -u | head -60
if [ $STATUS -ne 0 ]; then tail -60 "$WORK/archive.log"; exit $STATUS; fi

check_groups "$ARCHIVE/Products/Applications/Pointage.app" "(archive)" || exit 1

echo "### Contrôle de la signature Apple (export local)"
cp ExportOptions.plist "$WORK/check.plist"
plutil -replace destination -string export "$WORK/check.plist"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$WORK/check.plist" \
  -exportPath "$WORK/check" \
  "${AUTH[@]}" \
  > "$WORK/check.log" 2>&1
STATUS=$?
if [ $STATUS -ne 0 ]; then tail -60 "$WORK/check.log"; exit $STATUS; fi
(cd "$WORK/check" && unzip -q -o ./*.ipa -d ipa)
check_groups "$WORK/check/ipa/Payload/Pointage.app" "(signée par Apple)" || exit 1

echo "### Envoi sur TestFlight"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath "$WORK/export" \
  "${AUTH[@]}" \
  > "$WORK/export.log" 2>&1
STATUS=$?
grep -E "error|Upload succeeded|EXPORT (SUCCEEDED|FAILED)|\*\* " "$WORK/export.log" | head -40
[ $STATUS -eq 0 ] || tail -60 "$WORK/export.log"
exit $STATUS
