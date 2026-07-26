#!/bin/sh
# Self-sufficient video-mode CGI for the aalink WebUI.
#
# The stock aalinkFPV-video.cgi asked air_man (`nc 127.0.0.1 12355 get_all_video_modes`)
# for the list. We disable air_man (it oscillates the AP to ch165), which left the
# Video Mode dropdown EMPTY. This version reads the SAME data air_man used —
# /etc/sensors/modes_<sensor>.ini + /etc/sensors/mode_current — and applies a mode with
# the same cli+reload sequence air_man used. No air_man dependency.
echo "Content-type: application/json"
echo ""

ACTION=$(echo "$QUERY_STRING"  | sed -n 's/^.*action=\([^&]*\).*$/\1/p')
RAW_MODE=$(echo "$QUERY_STRING" | sed -n 's/^.*mode=\([^&]*\).*$/\1/p')

urldecode() { echo "$1" | sed 's/+/ /g;s/%/\\x/g' | xargs -0 printf "%b"; }

# Active sensor -> its modes table (both imx335 and imx415 tables ship; pick the one
# majestic is actually using).
SENSOR=$(grep -i sensorConfig /etc/majestic.yaml 2>/dev/null | grep -oE 'imx[0-9]+' | head -1)
[ -z "$SENSOR" ] && SENSOR=imx415
MODES_FILE=/etc/sensors/modes_${SENSOR}.ini
CUR_FILE=/etc/sensors/mode_current

# Labels = the quoted key left of '='; skip comments (;) / [MODES] / blanks.
mode_labels() {
  grep -E '^[[:space:]]*"' "$MODES_FILE" 2>/dev/null | sed -n 's/^[[:space:]]*"\([^"]*\)".*/\1/p'
}

case "$ACTION" in
  list)
    CURRENT=$(cat "$CUR_FILE" 2>/dev/null)
    MODES=$(mode_labels)
    echo "{ \"modes\": [$(echo "$MODES" | sed 's/.*/"&"/' | paste -sd,)], \"current\": \"$CURRENT\" }"
    ;;
  set)
    MODE=$(urldecode "$RAW_MODE")
    # Value = "<size> <fps> <exposure> '<crop>'"
    LINE=$(grep -F "\"$MODE\"" "$MODES_FILE" 2>/dev/null | head -1)
    VAL=$(echo "$LINE" | sed -n "s/^[^=]*=[[:space:]]*\"\(.*\)\"[[:space:]]*\$/\1/p")
    SIZE=$(echo "$VAL" | awk '{print $1}')
    FPS=$(echo  "$VAL" | awk '{print $2}')
    EXP=$(echo  "$VAL" | awk '{print $3}')
    CROP=$(echo "$VAL" | sed -n "s/^[^']*'\([^']*\)'.*/\1/p")
    if [ -n "$SIZE" ] && [ -n "$FPS" ]; then
      # Same sequence air_man used (crop passed as-is, incl. 'nocrop').
      cli -s .video0.size "$SIZE" && cli -s .video0.fps "$FPS" && \
        cli -s .isp.exposure "$EXP" && cli -s .fpv.roiRect "$CROP" && cli -s .fpv.roiQp 0
      /etc/init.d/S95majestic reload >/dev/null 2>&1
      # msposd's OSD canvas (-z WxH) is set from video0.size at START time only, so a
      # resolution change leaves it on the OLD canvas -> OSD renders mis-scaled/offset.
      # Restart msposd so build_args re-reads the new video0.size (backgrounded; it waits
      # on the majestic API to come back after the reload).
      (/etc/init.d/S99msposd restart >/dev/null 2>&1) &
      echo "$MODE" > "$CUR_FILE"
      echo "{ \"status\": \"ok\", \"mode\": \"$MODE\" }"
    else
      echo "{ \"status\": \"error\", \"msg\": \"unknown mode: $MODE\" }"
    fi
    ;;
  *)
    echo "{ \"status\": \"error\", \"msg\": \"unknown action\" }"
    ;;
esac
