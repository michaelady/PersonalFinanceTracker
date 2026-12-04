#!/usr/bin/env bash
# Build a Play-uploadable Android App Bundle (AAB).
# Signs with android/key.properties when it points at the PKCS12 upload key
# (alias zentho-upload). Otherwise the debug key — smoke only, not for Play.
# Never commit key.properties or the keystore. CI uses
# scripts/ci-configure-android-signing.sh and the ZENTHO_KEYSTORE_* secrets.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f android/key.properties ]]; then
  echo "Note: android/key.properties is missing. The AAB will be debug-signed." >&2
  echo "Copy android/key.properties.example → android/key.properties before Play upload." >&2
fi

flutter pub get
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols/appbundle

out="build/app/outputs/bundle/release/app-release.aab"
echo "AAB written to $out"
ls -lh "$out"
