#!/bin/bash
# ci/tests.sh
# Lance les tests unitaires sur le premier simulateur iPhone disponible (iOS le plus récent).
# À lancer après `xcodegen generate`. Utilisé par GitHub Actions et Codemagic.
set -uo pipefail

SIM_ID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
data = json.load(sys.stdin)["devices"]
runtimes = sorted((r for r in data if "iOS" in r), reverse=True)
for r in runtimes:
    for d in data[r]:
        if d["name"].startswith("iPhone"):
            print(d["udid"]); sys.exit(0)
')
if [ -z "$SIM_ID" ]; then
  echo "::error::Aucun simulateur iPhone disponible"
  exit 1
fi
echo "Simulateur : $SIM_ID"

LOG="${TMPDIR:-/tmp}/pointage-tests.log"
xcodebuild test \
  -project Pointage.xcodeproj \
  -scheme Pointage \
  -destination "id=$SIM_ID" \
  CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1
STATUS=$?
grep -E "Test Case .*(passed|failed)|error:|\*\* TEST (SUCCEEDED|FAILED)" "$LOG" | head -80
[ $STATUS -eq 0 ] || tail -60 "$LOG"
exit $STATUS
