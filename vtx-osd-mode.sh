#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# vtx-osd-mode.sh — switch the VTX between GROUND-OSD mode and STOCK mode.
#
#   ground : msposd forwards MSP over UDP + aalink exports its stats + the glyph
#            fonts are moved aside, so the VTX sends CLEAN video and the ground
#            station (PixelPilot / Windows GS) draws the OSD itself. This is what
#            makes a genuinely raw recording possible and what exposes aalink's
#            uplink %, which only exists air-side.
#   stock  : msposd renders the OSD into the video itself, no UDP forwarding,
#            aalink keeps its stats internal. Original OpenIPC behaviour.
#   status : report which mode is currently active.
#
# Toggles ONLY the msposd/aalink OSD wiring. It deliberately does not touch
# channel, bandwidth, THROUGHPUT_PCT, MAX_MCS_*, or MCS_SOURCE -- those are
# tuning choices, not part of this switch, and silently reverting them would
# change link behaviour behind your back.
#
# Usage:  ./vtx-osd-mode.sh ground|stock|status  [vtx-host]
# ---------------------------------------------------------------------------
set -uo pipefail

MODE="${1:-status}"
# VTX address: positional $2, or VTX= env, else the default 192.168.0.1 (the VTX
# in AP mode).  e.g.  ./vtx-osd-mode.sh ground        (uses 192.168.0.1)
#               or    ./vtx-osd-mode.sh ground 192.168.0.1
VTX="${2:-${VTX:-192.168.0.1}}"
GS_IP="${GS_IP:-192.168.0.10}"      # ground station (VRX) — where MSP/aalink are sent
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PSCP="${PSCP:-/c/Program Files/PuTTY/pscp.exe}"
PASS="${VTX_PASS:-12345}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# Forward-capable msposd. The stock APFPV image ships msposd2, which SILENTLY
# IGNORES -o (no MSP forwarding at all), so ground mode installs this patched
# build. Shipped in the repo; skip the swap if it's missing.
MSPOSD_PATCHED="$HERE/vtx-msposd/msposd_patched"
# The stock (non-forwarding) msposd2, shipped as a fallback so 'stock' can restore
# the original even if the on-board /usr/bin/msposd.stock backup is missing.
MSPOSD_STOCK="$HERE/vtx-msposd/msposd_stock"
# Host key: every reflash regenerates the board's dropbear key, so discover it on
# first contact (plink -batch prints the SHA256 for an unknown key) rather than
# pinning one. Override with HOSTKEY=SHA256:... to pin explicitly.
HOSTKEY="${HOSTKEY:-}"
if [ -z "$HOSTKEY" ]; then
  HOSTKEY=$("$PLINK" -ssh -batch -pw "$PASS" "root@$VTX" exit 2>&1 | grep -oE 'SHA256:[A-Za-z0-9+/=]+' | head -1)
fi
hk() { [ -n "$HOSTKEY" ] && printf -- '-hostkey %s' "$HOSTKEY"; }

sh_vtx() {   # run a script on the VTX; reads the script from stdin
  "$PLINK" -ssh -batch $(hk) -pw "$PASS" "root@$VTX" "$(cat)"
}
cp_vtx() { "$PSCP" -scp -batch $(hk) -pw "$PASS" "$1" "root@$VTX:$2"; }   # -scp: VTX has no sftp

case "$MODE" in

# -------------------------------------------------------------------- ground
ground)
  echo "== switching VTX $VTX to GROUND-OSD mode =="
  # Install the forward-capable msposd FIRST (stock msposd2 ignores -o, so without
  # this ground mode looks configured but forwards nothing). Persisted: /usr/bin is
  # on the JFFS2 overlay, so the swap survives reboots.
  if [ -f "$MSPOSD_PATCHED" ]; then
    echo "-- uploading patched msposd (forward-capable)"
    cp_vtx "$MSPOSD_PATCHED" /usr/bin/msposd_patched || { echo "msposd upload failed" >&2; exit 1; }
  else
    echo "-- ERROR: $MSPOSD_PATCHED not found — MSP forwarding needs it (stock msposd2 ignores -o)" >&2
    exit 1
  fi
  sh_vtx <<EOF
set -u
# Back up the ORIGINAL msposd init once (before we touch it), so 'stock' can
# restore the exact original options (incl. any --msp-hz flags we strip below).
[ -f /etc/init.d/S99msposd.orig ] || cp /etc/init.d/S99msposd /etc/init.d/S99msposd.orig

# 0. msposd binary: swap in the patched build we just uploaded (back up the stock
#    one once). msposd_patched lacks msposd2's --msp-hz/--render-hz/--msg-hz flags,
#    so strip those from the init line or it won't start.
if [ -f /usr/bin/msposd_patched ]; then
    [ -f /usr/bin/msposd.stock ] || cp /usr/bin/msposd /usr/bin/msposd.stock
    cp /usr/bin/msposd_patched /usr/bin/msposd
    chmod +x /usr/bin/msposd
    sed -i 's/ --msp-hz[= ]*[0-9]*//g; s/ --render-hz[= ]*[0-9]*//g; s/ --msg-hz[= ]*[0-9]*//g' /etc/init.d/S99msposd
fi

# 1. msposd: forward MSP to the ground station.
#    -d is REQUIRED, not optional: without it msposd runs in "Simple UART
#    Reading mode", never polls the FC, and the stream is 100% MSP_DISPLAYPORT
#    with no MSP_STATUS -- so there is no arm bit and auto-record can never fire.
if ! grep -q '^MSPOSD_TELEM_OUT=' /etc/init.d/S99msposd; then
    sed -i '5a MSPOSD_TELEM_OUT="$GS_IP:14550"' /etc/init.d/S99msposd
fi
sed -i 's|^MSPOSD_TELEM_OUT=.*|MSPOSD_TELEM_OUT="$GS_IP:14550"|' /etc/init.d/S99msposd
if ! grep -q '\-d -o \$MSPOSD_TELEM_OUT' /etc/init.d/S99msposd; then
    sed -i 's|-m \$msposd_tty -z \$size"|-m \$msposd_tty -z \$size -d -o \$MSPOSD_TELEM_OUT"|' /etc/init.d/S99msposd
fi

# 2. aalink: export its stats, and serve them over HTTP.
#    HTTP because the VTX has NO UDP-capable userspace tool at all -- busybox nc
#    rejects -u, busybox logger has no -R, and /dev/udp is unsupported by ash.
sed -i 's/^EXTERNAL_OSD=.*/EXTERNAL_OSD=1/' /etc/aalink.conf
ln -sf /tmp/aalink_ext.msg /var/www/aalink_ext.msg

# 3. Move the glyph atlases + the TTF aside so msposd cannot burn anything in.
#    The TTF matters too: leave it and the aalink status line stays burned into
#    the video even with the atlases gone.
mkdir -p /usr/share/fonts/disabled /usr/share/fonts/disabled_ttf
mv /usr/share/fonts/font_*.png /usr/share/fonts/disabled/ 2>/dev/null
# Move the FILES, not the directory: mv of a dir fails silently when the
# destination dir already exists, which left the TTF live and the aalink line
# still burned into the video.
mkdir -p /usr/share/fonts/disabled_ttf/truetype
mv /usr/share/fonts/truetype/*.ttf /usr/share/fonts/disabled_ttf/truetype/ 2>/dev/null

/etc/init.d/S99msposd restart >/dev/null 2>&1
[ -x /etc/init.d/S991aalink ] && /etc/init.d/S991aalink restart >/dev/null 2>&1
sleep 3
echo "-- msposd:"; ps w | grep '[m]sposd' | grep -v 'sh -c' | head -1
echo "-- aalink:"; ps w | grep '[a]alink' | grep -v 'sh -c' | head -1
echo "-- EXTERNAL_OSD:"; grep '^EXTERNAL_OSD' /etc/aalink.conf
echo "-- fonts live (want none):"; ls /usr/share/fonts/*.png 2>/dev/null | wc -l
EOF
  ;;

# --------------------------------------------------------------------- stock
stock)
  echo "== switching VTX $VTX to STOCK (VTX-rendered OSD) mode =="
  # Upload the shipped stock binary as a fallback, in case the on-board backup
  # (/usr/bin/msposd.stock, made at ground time) is missing.
  [ -f "$MSPOSD_STOCK" ] && cp_vtx "$MSPOSD_STOCK" /usr/bin/msposd.stock.shipped 2>/dev/null
  sh_vtx <<'EOF'
set -u
# 0. msposd binary: restore the stock build. Prefer the on-board backup made at
#    ground time (the exact original); fall back to the shipped stock binary.
if [ -f /usr/bin/msposd.stock ]; then
    cp /usr/bin/msposd.stock /usr/bin/msposd; chmod +x /usr/bin/msposd
elif [ -f /usr/bin/msposd.stock.shipped ]; then
    cp /usr/bin/msposd.stock.shipped /usr/bin/msposd; chmod +x /usr/bin/msposd
fi

# 1. msposd: restore from .orig if we have it, else strip our additions in place.
if [ -f /etc/init.d/S99msposd.orig ]; then
    cp /etc/init.d/S99msposd.orig /etc/init.d/S99msposd
else
    sed -i '/^MSPOSD_TELEM_OUT=/d' /etc/init.d/S99msposd
    sed -i 's| -d -o \$MSPOSD_TELEM_OUT||' /etc/init.d/S99msposd
fi

# 2. aalink keeps its stats internal again; drop the HTTP exposure.
sed -i 's/^EXTERNAL_OSD=.*/EXTERNAL_OSD=0/' /etc/aalink.conf
rm -f /var/www/aalink_ext.msg

# 3. Fonts back, so msposd can render the OSD into the video again.
mv /usr/share/fonts/disabled/*.png /usr/share/fonts/ 2>/dev/null
mkdir -p /usr/share/fonts/truetype
mv /usr/share/fonts/disabled_ttf/truetype/*.ttf /usr/share/fonts/truetype/ 2>/dev/null
rmdir /usr/share/fonts/disabled /usr/share/fonts/disabled_ttf/truetype /usr/share/fonts/disabled_ttf 2>/dev/null

/etc/init.d/S99msposd restart >/dev/null 2>&1
[ -x /etc/init.d/S991aalink ] && /etc/init.d/S991aalink restart >/dev/null 2>&1
sleep 3
echo "-- msposd (want NO -d -o):"; ps w | grep '[m]sposd' | grep -v 'sh -c' | head -1
echo "-- EXTERNAL_OSD:"; grep '^EXTERNAL_OSD' /etc/aalink.conf
echo "-- fonts live (want 6):"; ls /usr/share/fonts/*.png 2>/dev/null | wc -l
EOF
  ;;

# -------------------------------------------------------------------- status
status)
  sh_vtx <<'EOF'
set -u
fwd=no; grep -q '\-d -o' /etc/init.d/S99msposd 2>/dev/null && fwd=yes
ext=$(grep '^EXTERNAL_OSD' /etc/aalink.conf 2>/dev/null | cut -d= -f2)
lnk=no; [ -L /var/www/aalink_ext.msg ] && lnk=yes
png=$(ls /usr/share/fonts/*.png 2>/dev/null | wc -l)
ttf=$(ls /usr/share/fonts/truetype/*.ttf 2>/dev/null | wc -l)
echo "msposd UDP forwarding : $fwd"
echo "EXTERNAL_OSD          : $ext"
echo "aalink_ext.msg served : $lnk"
echo "glyph atlases live    : $png   (0 = ground mode, 6 = stock)"
echo "truetype live         : $ttf   (0 = ground mode, 1 = stock)"
if [ "$fwd" = yes ] && [ "$ext" = 1 ] && [ "$png" = 0 ]; then
    echo "=> MODE: ground (VTX sends clean video; ground draws the OSD)"
elif [ "$fwd" = no ] && [ "$ext" = 0 ] && [ "$png" != 0 ]; then
    echo "=> MODE: stock (VTX burns the OSD into the video)"
else
    echo "=> MODE: MIXED -- re-run with 'ground' or 'stock' to make it consistent"
fi
echo "-- msposd:"; ps w | grep '[m]sposd' | grep -v 'sh -c' | head -1
EOF
  ;;

*)
  echo "usage: $0 ground|stock|status [vtx-host]" >&2
  exit 2
  ;;
esac
