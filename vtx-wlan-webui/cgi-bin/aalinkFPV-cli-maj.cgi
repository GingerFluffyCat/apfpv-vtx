#!/bin/sh
echo "Content-type: application/json"
echo ""

ACTION=$(echo "$QUERY_STRING" | sed -n 's/^.*action=\([^&]*\).*$/\1/p')
VALUE=$(echo "$QUERY_STRING" | sed -n 's/^.*value=\([^&]*\).*$/\1/p')

json_escape() {
  # minimal JSON string escaping for paths (handles backslash + double quote)
  echo "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

get_sensorconfig() {
  cli -g .isp.sensorConfig 2>/dev/null
}

sensorconfig_enabled() {
  case "$1" in
    *_colortrans.bin) echo "true";;
    *) echo "false";;
  esac
}

sensorconfig_enable() {
  cur="$1"
  case "$cur" in
    *_colortrans.bin) echo "$cur"; return 0;;
  esac
  case "$cur" in
    *.bin) echo "${cur%.bin}_colortrans.bin"; return 0;;
  esac
  return 1
}

sensorconfig_disable() {
  cur="$1"
  case "$cur" in
    *_colortrans.bin) echo "${cur%_colortrans.bin}.bin"; return 0;;
    *) echo "$cur"; return 0;;
  esac
}

case "$ACTION" in
  get)
    mirror=$(cli -g .image.mirror 2>/dev/null)
    flip=$(cli -g .image.flip 2>/dev/null)
    if [ "$mirror" = "true" ] && [ "$flip" = "true" ]; then
      echo '{"flipped":true}'
    else
      echo '{"flipped":false}'
    fi
    ;;
  set)
    if [ "$VALUE" = "true" ]; then
      cli -s .image.mirror true >/dev/null 2>&1
      cli -s .image.flip true >/dev/null 2>&1
      killall -HUP majestic 2>/dev/null
      echo '{"result":"ok","flipped":true}'
    else
      cli -s .image.mirror false >/dev/null 2>&1
      cli -s .image.flip false >/dev/null 2>&1
      killall -HUP majestic 2>/dev/null
      echo '{"result":"ok","flipped":false}'
    fi
    ;;

  get_overshoot_fix)
    cur=$(get_sensorconfig)
    [ -z "$cur" ] && { echo '{"error":"missing sensorConfig"}'; exit 0; }
    en=$(sensorconfig_enabled "$cur")
    esc=$(json_escape "$cur")
    echo "{\"enabled\":$en,\"path\":\"$esc\"}"
    ;;

  set_overshoot_fix)
    cur=$(get_sensorconfig)
    [ -z "$cur" ] && { echo '{"error":"missing sensorConfig"}'; exit 0; }

    if [ "$VALUE" = "true" ]; then
      new=$(sensorconfig_enable "$cur") || { echo '{"error":"sensorConfig does not end with .bin"}'; exit 0; }
    else
      new=$(sensorconfig_disable "$cur")
    fi

    cli -s .isp.sensorConfig "$new" >/dev/null 2>&1
    killall -HUP majestic 2>/dev/null

    en=$(sensorconfig_enabled "$new")
    esc=$(json_escape "$new")
    echo "{\"result\":\"ok\",\"enabled\":$en,\"path\":\"$esc\"}"
    ;;

  get_hq_iframes)
    cur=$(cli -g .video0.qpDelta 2>/dev/null)
    case "$cur" in
      -12) en=false; level="off";;
      -9)  en=true;  level="mq";;
      -6)  en=true;  level="mqplus";;
      "" ) en=true;  level="hq";;
      * )  en=true;  level="hq";;
    esac
    [ -z "$cur" ] && cur_json=null || cur_json=$cur
    echo "{\"enabled\":$en,\"level\":\"$level\",\"qpDelta\":$cur_json}"
    ;;

  set_hq_iframes)
    case "$VALUE" in
      false|off)
        cli -s .video0.qpDelta -12 >/dev/null 2>&1
        en=false; level="off"; qpd=-12
        ;;
      mq)
        cli -s .video0.qpDelta -9 >/dev/null 2>&1
        en=true; level="mq"; qpd=-9
        ;;
      mqplus)
        cli -s .video0.qpDelta -6 >/dev/null 2>&1
        en=true; level="mqplus"; qpd=-6
        ;;
      true|hq|"")
        cli -d .video0.qpDelta >/dev/null 2>&1
        en=true; level="hq"; qpd=null
        ;;
      *)
        echo '{"error":"invalid hq_iframes value"}'
        exit 0
        ;;
    esac
    killall -HUP majestic 2>/dev/null
    echo "{\"result\":\"ok\",\"enabled\":$en,\"level\":\"$level\",\"qpDelta\":$qpd}"
    ;;

  # Keyframe interval in seconds (video0.gopSize). With the ground requesting an IDR on every
  # lost video packet / resume, a longer GOP mostly removes periodic IDR bitrate spikes.
  get_gop)
    cur=$(cli -g .video0.gopSize 2>/dev/null)
    case "$cur" in ''|*[!0-9.]*) cur=null;; esac
    echo "{\"gop\":$cur}"
    ;;

  set_gop)
    case "$VALUE" in
      1|2|3|5|10) ;;
      *) echo '{"error":"invalid gop (1|2|3|5|10)"}'; exit 0;;
    esac
    cli -s .video0.gopSize "$VALUE" >/dev/null 2>&1
    killall -HUP majestic 2>/dev/null
    echo "{\"result\":\"ok\",\"gop\":$VALUE}"
    ;;
  *)
    echo '{"error":"invalid action"}'
    ;;
esac
