#!/system/bin/sh
# Chẩn đoán nhanh trạng thái GNSS, XTRA, SUPL & Google NLP trong SukiSU / KernelSU Manager

MODDIR="${0%/*}"
echo "=============================================="
echo "  CHẨN ĐOÁN GNSS & GMS FIX v0.2.0-beta"
echo "=============================================="
sh "$MODDIR/gps_ctl.sh" status
echo "=============================================="
exit 0
