#!/bin/sh
echo "Content-type: application/json"
echo ""
ACTION=$(echo "$QUERY_STRING" | sed -n 's/^.*action=\([^&]*\).*$/\1/p')
CHANNEL=$(echo "$QUERY_STRING" | sed -n 's/^.*channel=\([^&]*\).*$/\1/p')
# air_man_ap disabled (it hard-switched the AP to ch165, breaking the station
# link). Serve list/current/set directly. `current` is returned as the RANGE
# matching the live width so the UI selects the right 20/40/80 option on reload.
C20="36 40 44 48 52 56 60 64 100 104 108 112 116 120 124 128 132 136 140 144 149 153 157 161 165"
C40="36_40 44_48 52_56 60_64 100_104 108_112 116_120 124_128 132_136 140_144 149_153 157_161"
C80="36_48 52_64 100_112 116_128 132_144 149_161"
case "$ACTION" in
  list)
    info=$(iw dev wlan0 info 2>/dev/null)
    P=$(echo "$info" | sed -n 's/.*channel \([0-9][0-9]*\).*/\1/p')
    W=$(echo "$info" | sed -n 's/.*width: \([0-9][0-9]*\) MHz.*/\1/p')
    CURRENT="$P"
    if [ "$W" = "40" ]; then
      for r in $C40; do a=${r%_*}; b=${r#*_}; { [ "$P" = "$a" ] || [ "$P" = "$b" ]; } && { CURRENT="$r"; break; }; done
    elif [ "$W" = "80" ]; then
      for r in $C80; do a=${r%_*}; b=${r#*_}; [ "$P" -ge "$a" ] 2>/dev/null && [ "$P" -le "$b" ] 2>/dev/null && { CURRENT="$r"; break; }; done
    fi
    echo "{ \"channels\": [$(echo "$C20 $C40 $C80" | tr ' ' '\n' | sed 's/.*/"&"/' | paste -sd,)], \"current\": \"$CURRENT\" }"
    ;;
  set)
    BW=20
    if [ -n "$CHANNEL" ]; then
      PRIMARY=$(echo "$CHANNEL" | cut -d_ -f1)
      if echo "$CHANNEL" | grep -q _; then
        SECOND=$(echo "$CHANNEL" | cut -d_ -f2)
        if [ $((SECOND - PRIMARY)) -le 4 ]; then BW=40; else BW=80; fi
      fi
      fw_setenv wlanchan "$PRIMARY"; fw_setenv wlanbw "$BW"
      /usr/bin/adapter stop >/dev/null 2>&1; sleep 1; /usr/bin/adapter start >/dev/null 2>&1
    fi
    echo "{ \"status\": \"ok\", \"channel\": \"$CHANNEL\", \"bw\": \"$BW\" }"
    ;;
esac
