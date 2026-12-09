#!/usr/bin/env python3
"""WordClock Georg – Web-UI-Test fuer Branch claude/fix-web-sync-led-flicker.
Nur Standardbibliothek. Aufruf: python wc_test.py [IP]
Die Uhr muss < 60 min seit Boot laufen (schreibende Endpoints)."""
import json, sys, threading, time, urllib.parse, urllib.request

IP = sys.argv[1] if len(sys.argv) > 1 else "192.168.178.73"
BASE = f"http://{IP}"

def get(path, timeout=5):
    t = time.perf_counter()
    with urllib.request.urlopen(BASE + path, timeout=timeout) as r:
        body = r.read()
    return (time.perf_counter() - t) * 1000, json.loads(body)

def post(path, **params):
    data = urllib.parse.urlencode(params).encode()
    t = time.perf_counter()
    try:
        with urllib.request.urlopen(BASE + path, data=data, timeout=5) as r:
            code, body = r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        code, body = e.code, e.read().decode()
    return (time.perf_counter() - t) * 1000, code, body

def stats(path, n=20):
    ts, errs = [], 0
    for _ in range(n):
        try:
            ts.append(get(path)[0])
        except Exception:
            errs += 1
        time.sleep(0.25)
    ts.sort()
    if ts:
        print(f"  {path:18s} n={len(ts)} err={errs} min={ts[0]:.0f} med={ts[len(ts)//2]:.0f} "
              f"p95={ts[int(len(ts)*0.95)-1]:.0f} max={ts[-1]:.0f} ms")
    else:
        print(f"  {path}: alle {n} Anfragen fehlgeschlagen")
    return ts

ok = True
def check(name, cond, detail=""):
    global ok
    ok &= bool(cond)
    print(f"  [{'OK ' if cond else 'FAIL'}] {name} {detail}")

print("== 0. Ausgangszustand")
_, st = get("/api/status-lite")
print("  ", {k: st.get(k) for k in ("state", "effect", "color", "brightness", "speed", "transition_ms", "uptime_s")})
orig = {k: st[k] for k in ("effect", "color", "brightness") if k in st}
if st.get("uptime_s", 0) > 3500:
    print("  WARNUNG: uptime > ~58 min – schreibende Endpoints evtl. gesperrt. Uhr neu starten.")

print("== 1. Antwortzeiten (Ruhe)")
stats("/api/live-status"); stats("/api/status-lite")

print("== 2. /api/preview -> Status pruefen")
for params, key, want in [
    ({"brightness": "77"}, "brightness", 77),
    ({"color": "#00FF40"}, "color", "#00FF40"),
    ({"effect": "colorloop", "transition_ms": "300"}, "effect", "colorloop"),
    ({"effect": "clock", "transition_ms": "300"}, "effect", "clock"),
]:
    ms, code, body = post("/api/preview", **params)
    time.sleep(0.6)
    _, s = get("/api/status-lite")
    got = s.get(key)
    match = str(got).lower() == str(want).lower()
    check(f"{params}", code == 200 and match, f"HTTP {code}, {ms:.0f} ms, {key}={got}"
          + ("" if code == 200 else f" body={body[:120]}"))

print("== 3. Lange Transition (5000 ms) – /api/live-status muss zuegig bleiben")
lat, errs, stop = [], [0], threading.Event()
def poller():
    while not stop.is_set():
        try:
            lat.append(get("/api/live-status", timeout=3)[0])
        except Exception:
            errs[0] += 1
        time.sleep(0.25)
th = threading.Thread(target=poller); th.start()
ms, code, _ = post("/api/preview", effect="colorloop", transition_ms="5000")
check("POST effect=colorloop transition_ms=5000", code == 200 and ms < 1000, f"HTTP {code}, {ms:.0f} ms")
time.sleep(6.5)
stop.set(); th.join()
lat.sort()
if lat:
    check("live-status waehrend Transition", errs[0] == 0 and lat[-1] < 1000,
          f"n={len(lat)} err={errs[0]} med={lat[len(lat)//2]:.0f} max={lat[-1]:.0f} ms")
else:
    check("live-status waehrend Transition", False, "keine Antworten")
_, s = get("/api/status-lite")
check("Effekt nach Transition = colorloop", s.get("effect") == "colorloop", f"effect={s.get('effect')}")

print("== 4. Zuruecksetzen auf Ausgangszustand")
ms, code, body = post("/api/preview", transition_ms="300", **orig)
print(f"  HTTP {code} {body[:120]}")
print("\nGESAMT:", "OK" if ok else "FEHLER – siehe oben")
