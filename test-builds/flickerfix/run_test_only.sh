#!/bin/bash
# Zweiter Lauf: nur Web-API-Test (keine Firmware-Aenderung). Ergebnis -> sensor.wc_flickerfix_test
IP=192.168.178.73
BASE=https://raw.githubusercontent.com/userkai14122001/wordclockv2/claude/sweet-newton-hy0xmj/test-builds/flickerfix
W=/tmp/wc_flickerfix; mkdir -p $W; cd $W
LOG=$W/run2.log; : > $LOG
TOKEN="${SUPERVISOR_TOKEN:-$(cat /run/s6/container_environment/SUPERVISOR_TOKEN 2>/dev/null)}"
post() {
  python3 - "$1" "$LOG" "$TOKEN" <<'PY'
import json, sys, urllib.request
state, logf, tok = sys.argv[1], sys.argv[2], sys.argv[3]
log = open(logf, encoding="utf-8", errors="replace").read()[-14000:]
body = json.dumps({"state": state, "attributes": {"friendly_name": "WordClock Flickerfix Test", "log": log}}).encode()
req = urllib.request.Request("http://supervisor/core/api/states/sensor.wc_flickerfix_test", data=body,
    headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
urllib.request.urlopen(req, timeout=10).read()
PY
}
command -v python3 >/dev/null || apk add --no-cache python3 >/dev/null 2>&1
post "run2-start"
curl -sfL -o wc_test.py "$BASE/wc_test.py?$(date +%s)" || { echo "download FEHLER" >> $LOG; post "error"; exit 1; }
curl -s -m 5 http://$IP/api/ota/info >> $LOG; echo >> $LOG
python3 -u wc_test.py $IP >> $LOG 2>&1
post "run2-done"
