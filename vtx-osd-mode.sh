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
# VTX address: positional $2, or VTX= env, else the default. (LAN address;
# 192.168.0.1 in AP mode.)  e.g.  ./vtx-osd-mode.sh ground 192.168.1.20
#                            or   VTX=192.168.1.20 ./vtx-osd-mode.sh ground
VTX="${2:-${VTX:-192.168.178.50}}"
GS_IP="${GS_IP:-192.168.0.10}"      # ground station, i.e. where MSP is sent
PLINK="${PLINK:-/c/Program Files/PuTTY/plink.exe}"
PASS="${VTX_PASS:-12345}"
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

case "$MODE" in

# -------------------------------------------------------------------- ground
ground)
  echo "== switching VTX $VTX to GROUND-OSD mode =="
  sh_vtx <<EOF
set -u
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
  sh_vtx <<'EOF'
set -u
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
