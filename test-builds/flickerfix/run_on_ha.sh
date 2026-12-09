#!/bin/bash
# Laeuft einmalig im HA-Add-on "Advanced SSH & Web Terminal" (Host-Netz, LAN).
# Flasht die Test-Firmware per ArduinoOTA auf WordClock Georg und testet die Web-API.
# Ergebnis -> sensor.wc_flickerfix_test (Attribut "log").
IP=192.168.178.73
BASE=https://raw.githubusercontent.com/userkai14122001/wordclockv2/claude/sweet-newton-hy0xmj/test-builds/flickerfix
FW_SHA=9e5a26531a0bea7d13a90aeb85d27b5eb216779086a3ca91897086262528dda0
W=/tmp/wc_flickerfix; mkdir -p $W; cd $W
LOG=$W/run.log; : > $LOG
TOKEN="${SUPERVISOR_TOKEN:-$(cat /run/s6/container_environment/SUPERVISOR_TOKEN 2>/dev/null)}"

say() { echo "$(date +%H:%M:%S) $*" >> $LOG; }
post() {  # $1 = state
  python3 - "$1" "$LOG" "$TOKEN" <<'EOF' 2>>$LOG
import json, sys, urllib.request
state, logf, tok = sys.argv[1], sys.argv[2], sys.argv[3]
log = open(logf, encoding="utf-8", errors="replace").read()[-14000:]
body = json.dumps({"state": state, "attributes": {"friendly_name": "WordClock Flickerfix Test", "log": log}}).encode()
req = urllib.request.Request("http://supervisor/core/api/states/sensor.wc_flickerfix_test", data=body,
    headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
urllib.request.urlopen(req, timeout=10).read()
EOF
}
fwver() { curl -s -m 5 http://$IP/api/ota/info | python3 -c 'import json,sys;print(json.load(sys.stdin).get("fw_version"))' 2>/dev/null; }

command -v python3 >/dev/null || apk add --no-cache python3 >> $LOG 2>&1
say "start"; post "start"
for f in wc_flickerfix_test.bin espota.py wc_test.py; do curl -sfL -o $f "$BASE/$f" || { say "download $f FEHLER"; post "error"; exit 1; }; done
echo "$FW_SHA  wc_flickerfix_test.bin" | sha256sum -c - >> $LOG 2>&1 || { say "SHA FEHLER"; post "error"; exit 1; }

say "Firmware vorher: $(fwver)"
say "=== BASELINE (alte Firmware) ==="; post "baseline"
python3 -u wc_test.py $IP >> $LOG 2>&1
say "=== FLASH ==="; post "flashing"
python3 -u espota.py -i $IP -p 3232 -a update123 -f wc_flickerfix_test.bin -r >> $LOG 2>&1; rc=$?
say "espota rc=$rc"
[ $rc -ne 0 ] && { post "error"; exit 1; }
for i in $(seq 1 30); do sleep 3; v=$(fwver); [ -n "$v" ] && [ "$v" != "None" ] && break; done
say "Firmware nach Flash: $v"
sleep 5
say "=== TEST (neue Firmware) ==="; post "testing"
python3 -u wc_test.py $IP >> $LOG 2>&1
say "warte 60 s (OTA-Autocheck nach 30 s darf nicht zurueck-updaten)"; sleep 60
say "Firmware nach 60 s: $(fwver)"
curl -s -m 5 http://$IP/api/status-lite >> $LOG; echo >> $LOG
say "done"; post "done"
