#!/usr/bin/env bash
set -euo pipefail

BASE="$(cd "$(dirname "$0")/.." && pwd)"
MOD="$BASE/module"
WORK="$BASE/tests/fixtures"

pass() { echo "[PASS] $*"; }
fail() { echo "[FAIL] $*" >&2; exit 1; }

echo "=== TEST 1: Shell syntax check (sh -n) ==="
for f in customize.sh service.sh action.sh uninstall.sh; do
  sh -n "$MOD/$f" || fail "sh -n failed on $f"
done
pass "All 4 shell scripts passed sh -n"

echo "=== TEST 2: No model lock / no /product/overlay mount check ==="
if grep -q "abort" "$MOD/customize.sh"; then
  fail "customize.sh must not abort/model-lock"
fi
if [ -d "$MOD/system/product" ]; then
  fail "v1.1 must not touch /system/product (uses native Fabricated RRO)"
fi
pass "Zero model lock & zero /product mount risk"

echo "=== TEST 3: Fabricated RRO commands check ==="
for name in Z9GmsLocNetEn Z9GmsLocNetPkg Z9GmsLocFusedEn Z9GmsLocFusedPkg Z9GmsLocGeoEn Z9GmsLocGeoPkg; do
  grep -q "$name" "$MOD/customize.sh" || fail "Missing $name in customize.sh"
  grep -q "$name" "$MOD/service.sh" || fail "Missing $name in service.sh"
  grep -q "$name" "$MOD/uninstall.sh" || fail "Missing $name in uninstall.sh"
done
pass "All 6 Fabricated RRO entries present in install/service/uninstall"

echo "=== TEST 4: gps.conf surgical diff check ==="
GPS="$MOD/system/vendor/etc/gps.conf"
STOCK="$WORK/stock_gps.conf"
[ -f "$GPS" ] || fail "Missing $GPS"
grep -q '^SUPL_HOST=supl\.google\.com$' "$GPS" || fail "SUPL_HOST not set cleanly"
grep -q '^SUPL_PORT=7275$' "$GPS" || fail "SUPL_PORT not set cleanly"
DIFF_LINES=$( (diff -a -u "$STOCK" "$GPS" || true) | grep -E '^[+-][^+-]' | wc -l)
echo "gps.conf changed lines vs stock: $DIFF_LINES (expected 4: -2 commented, +2 active)"
[ "$DIFF_LINES" -eq 4 ] || fail "Unexpected diff size in gps.conf ($DIFF_LINES != 4)"
pass "gps.conf matches stock V2361A byte-for-byte except SUPL_HOST/SUPL_PORT"

echo "=== TEST 5: module.prop alpha metadata & updateJson ==="
PROP="$MOD/module.prop"
grep -q '^version=v0.0.1-alpha$' "$PROP" || fail "version must be v0.0.1-alpha"
grep -q '^versionCode=1$' "$PROP" || fail "versionCode must be 1"
grep -q '^updateJson=https://raw.githubusercontent.com/Haicu256/iqoo-z9-cn-gps-fix/main/update.json$' "$PROP" || fail "updateJson missing"
python3 -m json.tool "$BASE/update.json" >/dev/null || fail "update.json invalid"
pass "module.prop alpha metadata + update.json valid"

echo "=== ALL 5 TEST SUITES PASSED 100%! ==="
