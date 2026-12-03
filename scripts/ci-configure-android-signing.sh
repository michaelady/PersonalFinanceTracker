#!/usr/bin/env bash
# Point Gradle at the upload keystore from GitHub Actions secrets.
#
# Secrets (all four required, otherwise the release build keeps the debug key):
#   ZENTHO_KEYSTORE_BASE64, ZENTHO_KEYSTORE_PASSWORD, ZENTHO_KEY_PASSWORD, ZENTHO_KEY_ALIAS
#
# The PKCS12 file and key.properties are written under RUNNER_TEMP only.
# They are not placed in the workspace, not uploaded as artifacts, and not committed.
# This script does not print secret values. Do not run it under xtrace (bash -x).
set -euo pipefail

if [[ -z "${RUNNER_TEMP:-}" || -z "${GITHUB_ENV:-}" ]]; then
  echo "RUNNER_TEMP and GITHUB_ENV are required (GitHub Actions)." >&2
  exit 1
fi

if [[ -n "${GITHUB_WORKSPACE:-}" ]]; then
  case "$RUNNER_TEMP" in
    "$GITHUB_WORKSPACE"|"$GITHUB_WORKSPACE"/*)
      echo "Refusing to write the upload keystore inside the workspace." >&2
      exit 1
      ;;
  esac
fi

missing=0
for name in ZENTHO_KEYSTORE_BASE64 ZENTHO_KEYSTORE_PASSWORD ZENTHO_KEY_PASSWORD ZENTHO_KEY_ALIAS; do
  if [[ -z "${!name:-}" ]]; then
    echo "Secret ${name} is not set."
    missing=1
  fi
done
if [[ "$missing" -eq 1 ]]; then
  echo "Upload keystore secrets are incomplete. Release build will use the debug key."
  echo "ZENTHO_SIGNING=debug" >> "$GITHUB_ENV"
  exit 0
fi

umask 077
python3 - << 'PY'
import base64
import os
from pathlib import Path

runner = Path(os.environ["RUNNER_TEMP"])
keystore = runner / "zentho-upload.p12"
props = runner / "zentho-key.properties"
raw = "".join(os.environ["ZENTHO_KEYSTORE_BASE64"].split())
data = base64.b64decode(raw, validate=False)
if not data:
    raise SystemExit("Decoded upload keystore is empty.")
keystore.write_bytes(data)
os.chmod(keystore, 0o600)
props.write_text(
    "\n".join(
        [
            f"storePassword={os.environ['ZENTHO_KEYSTORE_PASSWORD']}",
            f"keyPassword={os.environ['ZENTHO_KEY_PASSWORD']}",
            f"keyAlias={os.environ['ZENTHO_KEY_ALIAS']}",
            f"storeFile={keystore}",
            "storeType=PKCS12",
            "",
        ]
    )
)
os.chmod(props, 0o600)
print(f"Decoded upload keystore ({len(data)} bytes).")
PY

props="${RUNNER_TEMP}/zentho-key.properties"
{
  echo "ZENTHO_KEY_PROPERTIES=${props}"
  echo "ZENTHO_SIGNING=upload"
} >> "$GITHUB_ENV"
echo "Upload keystore configured for release signing."
