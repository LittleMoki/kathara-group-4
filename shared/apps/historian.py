#!/usr/bin/env python3
"""OT Historian: polls PLC A/B every 5 s (Modbus/TCP, read only), stores the samples
locally and PUSHES new samples to the Historian Replica in the Industrial DMZ
(HTTP POST /api/ingest). The replica never connects into OT: OT-initiated, one-way."""
import json, sys, time, urllib.request
sys.path.insert(0, "/shared/apps")
from modbus import read_holding

PLCS = {"PLC-A": "10.40.31.10", "PLC-B": "10.40.32.10"}
REPLICA = "http://10.4.200.20:8080/api/ingest"
STORE = "/var/lib/historian/history.csv"
buf, last_push = [], 0
while True:
    for name, ip in PLCS.items():
        try:
            r = read_holding(ip, 0, 6)
            row = {"ts": time.strftime("%F %T"), "plc": name, "temperature": r[0] / 10, "pressure": r[1],
                   "rpm": r[2], "units": r[3], "status": "RUN" if r[4] else "STOP"}
            buf.append(row)
            with open(STORE, "a") as f:
                f.write("{ts},{plc},{temperature},{pressure},{rpm},{units},{status}\n".format(**row))
        except Exception as e:
            print(time.strftime("%F %T"), "poll", name, "FAIL", e, flush=True)
    if buf and time.time() - last_push >= 10:
        try:
            req = urllib.request.Request(REPLICA, data=json.dumps({"source": "ot-historian", "rows": buf}).encode(),
                                         headers={"Content-Type": "application/json"}, method="POST")
            with urllib.request.urlopen(req, timeout=4) as resp:
                print(time.strftime("%F %T"), "push", len(buf), "rows ->", REPLICA, resp.status, flush=True)
            buf, last_push = [], time.time()
        except Exception as e:
            print(time.strftime("%F %T"), "push FAIL (kept %d rows in buffer):" % len(buf), e, flush=True)
            buf = buf[-500:]
    time.sleep(5)
