#!/usr/bin/env python3
"""SCADA / HMI poller. Usage: poller.py <role> <interval> NAME=IP [NAME=IP ...]
Reads the PLC holding registers over Modbus/TCP, logs one line per poll and
(for SCADA) renders /var/www/html/index.html as a small dashboard."""
import html, sys, time
sys.path.insert(0, "/shared/apps")
from modbus import read_holding, REG_NAMES

role, interval = sys.argv[1], float(sys.argv[2])
plcs = [a.split("=") for a in sys.argv[3:]]
while True:
    rows = []
    for name, ip in plcs:
        try:
            r = read_holding(ip, 0, 6)
            line = "%s %s %s OK temp=%.1fC pressure=%dkPa rpm=%d units=%d status=%s setpoint=%.1fC" % (
                time.strftime("%F %T"), role, name, r[0] / 10, r[1], r[2], r[3], "RUN" if r[4] else "STOP", r[5] / 10)
            rows.append((name, ip, "OK", r))
        except Exception as e:
            line = "%s %s %s FAIL %s" % (time.strftime("%F %T"), role, name, e)
            rows.append((name, ip, "FAIL: %s" % e, None))
        print(line, flush=True)
    if role == "SCADA":
        cells = "".join("<tr><td>%s</td><td>%s</td><td>%s</td>%s</tr>" % (
            n, ip, html.escape(st), "".join("<td>%s</td>" % v for v in (r or [""] * 6))) for n, ip, st, r in rows)
        page = ("<html><head><meta http-equiv='refresh' content='3'><title>SCADA</title></head><body>"
                "<h2>Group 4 SCADA - live PLC data (Modbus/TCP)</h2><p>%s</p><table border=1 cellpadding=4>"
                "<tr><th>PLC</th><th>IP</th><th>Status</th>%s</tr>%s</table></body></html>") % (
            time.strftime("%F %T"), "".join("<th>%s</th>" % n for n in REG_NAMES), cells)
        open("/var/www/html/index.html.tmp", "w").write(page)
        import os; os.replace("/var/www/html/index.html.tmp", "/var/www/html/index.html")
    time.sleep(interval)
