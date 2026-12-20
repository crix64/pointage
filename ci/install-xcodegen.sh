#!/bin/bash
# ci/install-xcodegen.sh
# Installe XcodeGen rapidement (téléchargement direct), brew en secours.
set -e
if ! command -v xcodegen >/dev/null; then
  curl -fsSL -o /tmp/xcodegen.zip https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip \
    && unzip -q -o /tmp/xcodegen.zip -d /tmp/xcodegen \
    && sudo cp /tmp/xcodegen/xcodegen/bin/xcodegen /usr/local/bin/ \
    && sudo cp -R /tmp/xcodegen/xcodegen/share/xcodegen /usr/local/share/ \
    || HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
fi
xcodegen --version
