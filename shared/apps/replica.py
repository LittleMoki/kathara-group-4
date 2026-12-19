#!/usr/bin/env python3
"""Historian Replica (Industrial DMZ, port 8080).
POST /api/ingest   - accepted ONLY from the OT Historian 10.40.10.20 (push from OT)
GET  /api/latest   - latest sample per PLC (read by the ERP server in IT)
GET  /             - human readable page"""
import json, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

OT_HISTORIAN = "10.40.10.20"
STORE = "/var/lib/replica/history.csv"
latest, total = {}, 0

class H(BaseHTTPRequestHandler):
    def _send(self, code, body, ctype="application/json"):
        b = body.encode()
        self.send_response(code); self.send_header("Content-Type", ctype); self.send_header("Content-Length", str(len(b)))
        self.end_headers(); self.wfile.write(b)

    def do_POST(self):
        global total
        if self.path != "/api/ingest" or self.client_address[0] != OT_HISTORIAN:
            return self._send(403, '{"error":"forbidden"}')
        rows = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))["rows"]
        with open(STORE, "a") as f:
            for r in rows:
                latest[r["plc"]] = r; total += 1
                f.write(json.dumps(r) + "\n")
        self._send(200, json.dumps({"stored": len(rows), "total": total}))

    def do_GET(self):
        if self.path == "/api/latest":
            return self._send(200, json.dumps({"updated": time.strftime("%F %T"), "total_samples": total, "plcs": latest}))
        rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (
            r["plc"], r["ts"], r["temperature"], r["pressure"], r["units"], r["status"]) for r in latest.values())
        self._send(200, "<html><body><h2>Historian Replica (IDMZ)</h2><p>samples received from OT: %d</p>"
                        "<table border=1><tr><th>PLC</th><th>time</th><th>temp C</th><th>kPa</th><th>units</th>"
                        "<th>status</th></tr>%s</table></body></html>" % (total, rows), "text/html")

    def log_message(self, fmt, *a):
        print(time.strftime("%F %T"), self.client_address[0], fmt % a, flush=True)

ThreadingHTTPServer(("0.0.0.0", 8080), H).serve_forever()
