#!/usr/bin/env bash
# ============================================================
# virtual-display.sh — buat virtual display (display 2) di Hyprland
# dan bind ke workspace, sekalian atur resolusi + nama display.
#
# Usage:
#   virtual-display.sh                       # default: HEADLESS-1, 1280x720@60 (ws 6)
#   virtual-display.sh --name MYDISP          # ganti nama display
#   virtual-display.sh --name MYDISP 800x600  # nama + resolusi
#   virtual-display.sh --name MYDISP 800x600 30   # nama + resolusi + rate
#   virtual-display.sh 1280x720 30            # resolusi + rate (nama default)
#   virtual-display.sh off                    # hapus SEMUA virtual display
#   virtual-display.sh --name MYDISP off      # hapus SATU display bernama MYDISP
#
# Env override (kalau argumen tidak diberikan):
#   VIRTUAL_DISPLAY_NAME  (default HEADLESS-1)
#   VIRTUAL_DISPLAY_WS    (default 6)
#   VIRTUAL_DISPLAY_RES   (default 1280x720)
#   VIRTUAL_DISPLAY_RATE  (default 60)
#   VIRTUAL_DISPLAY_BACKEND (default headless)
#
# Catatan:
#   - Headless output default 1080p, tapi resolusi BISA di-override
#     via 'hyprctl keyword monitor <name>, WxH@rate, auto, 1'.
#   - Backend 'wayland' = output sebagai window (bisa di-drag, resize bebas).
#     Backend 'headless' = output tanpa window (buat OBS/Zoom capture).
# ============================================================

set -euo pipefail

# ---------- Default ----------
NAME="${VIRTUAL_DISPLAY_NAME:-HEADLESS-1}"
WS="${VIRTUAL_DISPLAY_WS:-6}"
RES="${VIRTUAL_DISPLAY_RES:-1280x720}"
RATE="${VIRTUAL_DISPLAY_RATE:-60}"
BACKEND="${VIRTUAL_DISPLAY_BACKEND:-headless}"

# True kalau user eksplisit kasih nama (via --name / env VIRTUAL_DISPLAY_NAME).
# Dipakai untuk bedakan "off" (hapus SEMUA) vs "off --name X" (hapus satu).
if [[ -n "${VIRTUAL_DISPLAY_NAME:-}" ]]; then
    NAME_EXPLICIT=1
else
    NAME_EXPLICIT=0
fi

log() { echo "[virtual-display] $*" >&2; }

usage() {
    sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

# ---------- Parse argumen ----------
# Dukung --name / -n di posisi mana pun, lalu sisanya dianggap
# [resolusi] [rate] atau 'off'/'remove'.
args=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --name|-n)
            NAME="${2:?--name butuh nilai}"; NAME_EXPLICIT=1; shift 2 ;;
        --ws|-w)
            WS="${2:?--ws butuh nilai}"; shift 2 ;;
        --backend|-b)
            BACKEND="${2:?--backend butuh nilai}"; shift 2 ;;
        -h|--help)
            usage 0 ;;
        *)
            args+=("$1"); shift ;;
    esac
done

# Sisa argumen posisi: resolusi [rate] ATAU off/remove
if [[ ${#args[@]} -ge 1 ]]; then
    case "${args[0]}" in
        off|remove)
            MODE=off ;;
        *)
            RES="${args[0]}"
            [[ ${#args[@]} -ge 2 ]] && RATE="${args[1]}"
            MODE=create ;;
    esac
else
    MODE=create
fi

# ---------- Hapus mode ----------
if [[ "$MODE" == "off" ]]; then
    if [[ "$NAME_EXPLICIT" == "1" ]]; then
        # Hapus SATU display spesifik
        if hyprctl monitors all 2>/dev/null | grep -q "^Monitor $NAME"; then
            hyprctl output remove "$NAME"
            log "removed $NAME"
        else
            log "$NAME tidak ada, skip."
        fi
    else
        # Hapus SEMUA virtual display.
        # Virtual display dikenali dari 'make'/'model' kosong (monitor fisik
        # selalu punya make/model, e.g. 'AU Optronics'). Monitor fisik
        # (eDP-1, HDMI-A-1, DP-1, dst) TIDAK pernah dihapus.
        removed=0
        while read -r vname; do
            [[ -z "$vname" ]] && continue
            hyprctl output remove "$vname"
            log "removed $vname"
            removed=1
        done < <(hyprctl -j monitors all 2>/dev/null | python3 -c '
import json, sys
try:
    mons = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for m in mons:
    make = (m.get("make") or "").strip()
    model = (m.get("model") or "").strip()
    name = m.get("name", "")
    # Virtual display: make + model kosong. Monitor fisik punya make.
    if not make and not model and name:
        print(name)
')
        if [[ "$removed" == "0" ]]; then
            log "tidak ada virtual display untuk dihapus."
        fi
    fi
    exit 0
fi

# ---------- Validasi ----------
if ! hyprctl version >/dev/null 2>&1; then
    log "ERROR: Hyprland tidak jalan / hyprctl tidak ditemukan."
    exit 1
fi
if ! [[ "$RES" =~ ^[0-9]+x[0-9]+$ ]]; then
    log "ERROR: resolusi '$RES' invalid. Format: WIDTHxHEIGHT (contoh 1280x720)."
    exit 1
fi
if ! [[ "$RATE" =~ ^[0-9]+$ ]]; then
    log "ERROR: refresh '$RATE' invalid. Harus angka (contoh 60)."
    exit 1
fi

# ---------- Idempotent: hapus dulu kalau ada ----------
if hyprctl monitors all 2>/dev/null | grep -q "^Monitor $NAME"; then
    log "$NAME sudah ada, remove dulu..."
    hyprctl output remove "$NAME"
    sleep 0.5
fi

# ---------- Buat output ----------
log "membuat ${BACKEND} output: $NAME"
hyprctl output create "$BACKEND" "$NAME"

# Tunggu terdaftar
for _ in {1..20}; do
    hyprctl monitors all 2>/dev/null | grep -q "^Monitor $NAME" && break
    sleep 0.2
done
if ! hyprctl monitors all 2>/dev/null | grep -q "^Monitor $NAME"; then
    log "ERROR: $NAME gagal dibuat."
    exit 1
fi

# ---------- Atur resolusi (SELALU dijalankan) ----------
log "mengatur resolusi: ${RES}@${RATE}"
hyprctl keyword monitor "$NAME, ${RES}@${RATE}, auto, 1"
sleep 0.5

ACTUAL=$(hyprctl monitors all 2>/dev/null | grep -A6 "^Monitor $NAME" | grep -oE '[0-9]+x[0-9]+@[0-9.]+' | head -1)
log "resolusi aktual: ${ACTUAL:-unknown}"

# ---------- Bind workspace (DINAMIS ke nama display aktual) ----------
# Ini kunci agar ws target TIDAK BOCOR ke display utama.
# 'hyprctl keyword workspace' override rule statis di config.
log "bind workspace $WS ke monitor $NAME"
hyprctl keyword workspace "$WS, monitor:$NAME"

# Aktifkan workspace di display virtual supaya binding langsung terpasang
hyprctl dispatch workspace "$WS" >/dev/null 2>&1 || true

# Pastikan workspace itu benar-benar nangkring di monitor virtual
sleep 0.3
BOUND_MON=$(hyprctl workspaces 2>/dev/null | grep -A3 "workspace ID $WS " | grep -oE 'monitor [A-Za-z0-9-]+' | head -1 | awk '{print $2}')
if [[ "${BOUND_MON:-}" == "$NAME" ]]; then
    log "OK: workspace $WS terkunci di $NAME (tidak bocor ke display utama)."
else
    log "PERINGATAN: workspace $WS belum di $NAME (sekarang di ${BOUND_MON:-?})."
    log "           Cek binding — mungkin ada workspace lain yang conflict."
fi

log "done. $NAME @ ${RES}@${RATE} aktif, workspace $WS di-bind."
log "   pindah ke display 2: SUPER+$WS"
log "   forward ke OBS/Zoom: source 'Screen Capture (PipeWire)' -> $NAME"
