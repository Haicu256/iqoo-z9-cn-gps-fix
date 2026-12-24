#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$ROOT/dist"
OUT_ZIP="$OUT_DIR/iQOO_Z9_CN_GNSS_GMS_Fix_v0.2.0-beta.zip"

mkdir -p "$OUT_DIR"
rm -f "$OUT_ZIP"

cd "$ROOT/module"
chmod 0755 customize.sh service.sh action.sh uninstall.sh gps_ctl.sh
chmod 0644 module.prop system/vendor/etc/gps.conf webroot/index.html
[ -f apk/Z9GpsFixCompanion.apk ] && chmod 0644 apk/Z9GpsFixCompanion.apk
zip -r -9 "$OUT_ZIP" . -x '*.idsig'

ls -lh "$OUT_ZIP"
sha256sum "$OUT_ZIP"
