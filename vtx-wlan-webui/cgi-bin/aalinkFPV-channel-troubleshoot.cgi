#!/bin/sh
echo "Content-type: application/json"
echo ""

ACTION=$(echo "$QUERY_STRING" | sed -n 's/.*action=\([^&]*\).*/\1/p')
CHANNEL=$(echo "$QUERY_STRING" | sed -n 's/.*channel=\([^&]*\).*/\1/p' | cut -d'_' -f1)

ADAPTER_FILE="/usr/bin/adapter"

# Backup adapter before modification
[ ! -f "${ADAPTER_FILE}.bak" ] && cp "$ADAPTER_FILE" "${ADAPTER_FILE}.bak"

if [ "$ACTION" = "set" ] && [ -n "$CHANNEL" ]; then
    sed -i "s/^channel=.*/channel=$CHANNEL/" "$ADAPTER_FILE"
    HT_LINE=$(grep 'ht_capab=' "$ADAPTER_FILE")

    if echo "$QUERY_STRING" | grep -q '_'; then
        # Range channel xx_yy → ensure 40MHz capabilities exist
        if ! echo "$HT_LINE" | grep -q '\[HT40+\]'; then
            sed -i 's/ht_capab="\([^"]*\)"/ht_capab="[HT40+][HT40-]\1"/' "$ADAPTER_FILE"
        fi
    else
        # Single channel → remove 40MHz capabilities
        sed -i 's/\[HT40[+-]\]//g' "$ADAPTER_FILE"
    fi

    echo '{"status":"ok"}'
    (sleep 1; reboot) >/dev/null 2>&1 &

elif [ "$ACTION" = "restore" ]; then
    sed -i 's/^channel=.*/channel=157/' "$ADAPTER_FILE"
    sed -i 's/^ht_capab=.*$/ht_capab="[HT40+][HT40-][SHORT-GI-20][SHORT-GI-40][TX-STBC][RX-STBC1]"/' "$ADAPTER_FILE"

    echo '{"status":"ok"}'
    (sleep 1; reboot) >/dev/null 2>&1 &

else
    echo '{"status":"error","msg":"invalid action"}'
fi
