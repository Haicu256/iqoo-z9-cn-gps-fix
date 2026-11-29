#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$ROOT/dist"
OUT_ZIP="$OUT_DIR/iQOO_Z9_CN_GNSS_GMS_Fix_v0.0.1-alpha.zip"

mkdir -p "$OUT_DIR"
rm -f "$OUT_ZIP"

cd "$ROOT/module"
chmod 0755 customize.sh service.sh action.sh uninstall.sh
chmod 0644 module.prop system/vendor/etc/gps.conf
zip -r -9 "$OUT_ZIP" .

ls -lh "$OUT_ZIP"
sha256sum "$OUT_ZIP"
